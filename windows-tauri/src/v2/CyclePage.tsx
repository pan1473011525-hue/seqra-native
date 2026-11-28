import { useMemo, useState } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { cycleColumns, cycleRange, isCurrentCycle, isOverdue, monthDay, shiftCycle, todayStr, type CycleMode, type GanttColumn } from "./dates";
import { ConfirmDialog, ContextMenu, Segmented, type MenuItem } from "./ui";

const modeLabels: { value: CycleMode; label: string }[] = [
  { value: "week", label: "周视图" },
  { value: "month", label: "月视图" },
  { value: "quarter", label: "季度视图" },
];
const backLabels: Record<CycleMode, string> = { week: "本周", month: "本月", quarter: "本季" };
type StatusFilter = "all" | "pending" | "done";

export function CyclePage() {
  const app = useApp();
  const [carryover, setCarryover] = useState(false);
  const [deadline, setDeadline] = useState("");
  const [filter, setFilter] = useState<StatusFilter>("all");
  const [menu, setMenu] = useState<{ task: TaskV2; x: number; y: number } | null>(null);
  const [pendingDelete, setPendingDelete] = useState<TaskV2 | null>(null);
  const mode = app.cycleMode;
  const anchor = app.cycleAnchor;
  const range = cycleRange(mode, anchor);
  const current = isCurrentCycle(mode, anchor);

  const tasks = useMemo(() => {
    const filtered = app.executionTasks
      .filter(t => t.start <= range.end && t.end >= range.start)
      .filter(t => (!carryover || (t.status !== "已完成" && t.start < range.start)) && (!deadline || t.end === deadline))
      .filter(t => filter === "all" || (filter === "done" ? t.status === "已完成" : t.status !== "已完成"));
    return filtered.sort((a, b) => a.start.localeCompare(b.start) || priorityWeight(a) - priorityWeight(b));
  }, [app.executionTasks, range.start, range.end, filter, carryover, deadline]);

  const allInRange = useMemo(() => app.executionTasks.filter(t => t.start <= range.end && t.end >= range.start), [app.executionTasks, range.start, range.end]);

  const columns = useMemo(() => cycleColumns(mode, anchor), [mode, anchor]);

  const menuItems = (task: TaskV2): MenuItem[] => [
    { label: app.isFocus(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
    { label: "编辑", onSelect: () => window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: task.id })) },
    { label: "移到回收站", danger: true, onSelect: () => setPendingDelete(task) },
  ];

  return (
    <div className="v2-page v2-cycle-page">
      <div className="v2-cycle-controls">
        <div className="v2-cycle-controls-row">
          <Segmented options={modeLabels} value={mode} onChange={app.setCycleMode} />
          <div className="v2-cycle-navigation">
            <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, -1))} aria-label="上一期"><ChevronLeft size={14} /></button>
            <button type="button" className={`v2-cycle-range${current ? " current" : ""}`} onClick={() => app.setCycleAnchor(todayStr())} title={`回到${backLabels[mode]}`}>{range.label}</button>
            <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, 1))} aria-label="下一期"><ChevronRight size={14} /></button>
          </div>
          <button type="button" className="v2-back-today" onClick={() => app.setCycleAnchor(todayStr())}>回到本期</button>
        </div>
        <div className="v2-cycle-controls-row">
          <Segmented options={[{ value: "all", label: "全部" }, { value: "pending", label: "未完成" }, { value: "done", label: "已完成" }]} value={filter} onChange={setFilter} />
          <button className={`v2-btn v2-btn-secondary${carryover ? " selected" : ""}`} aria-pressed={carryover} onClick={() => { setCarryover(v => !v); setDeadline(""); }}>跨期未完成</button>
          <select aria-label="按截止日筛选" className="v2-input v2-deadline-filter" value={deadline} onChange={event => { setDeadline(event.target.value); setCarryover(false); }}>
            <option value="">截止日期</option>
            {[...new Set([...allInRange.map(task => task.end), ...(deadline ? [deadline] : [])])].sort().map(day => <option key={day} value={day}>{monthDay(day)}</option>)}
          </select>
          <button className="v2-btn v2-clear-date-filter" onClick={() => { setDeadline(""); setCarryover(false); }}>显示全部日期</button>
        </div>
      </div>

      <div className="v2-gantt-card">
        {tasks.length === 0 ? (
          <div className="v2-gantt-empty">{allInRange.length === 0 ? "本周期暂无任务" : "当前筛选条件下暂无任务"}</div>
        ) : (
          <div className="v2-gantt" style={{ gridTemplateColumns: `200px repeat(${columns.length}, minmax(0, 1fr))` }}>
            <div className="v2-gantt-corner">任务</div>
            {columns.map((column, i) => (
              <div key={i} className={`v2-gantt-scale${column.isToday ? " today" : ""}`}>
                {column.sub ? <span className="v2-gantt-scale-sub">{column.sub}</span> : null}
                <span className="v2-gantt-scale-label">{column.label}</span>
              </div>
            ))}
            {tasks.map(task => (
              <GanttRow key={task.id} task={task} steps={app.stepsOf(task.id)} relation={[app.spaceById(task.spaceId)?.name, app.branchById(task.spaceModuleId)?.name].filter(Boolean).join(" / ")} columns={columns} rangeStart={range.start} rangeEnd={range.end}
                selected={app.selectedTaskId === task.id}
                onClick={() => app.selectTask(task.id)}
                onContextMenu={(x, y) => setMenu({ task, x, y })} />
            ))}
          </div>
        )}
      </div>
      {menu ? <ContextMenu x={menu.x} y={menu.y} items={menuItems(menu.task)} onClose={() => setMenu(null)} /> : null}
      {pendingDelete ? <ConfirmDialog title="移到回收站" message={`「${pendingDelete.title}」将保留 15 天，随后自动彻底删除。`} confirmLabel="移入回收站" danger onConfirm={() => { void app.softDeleteTask(pendingDelete); setPendingDelete(null); }} onCancel={() => setPendingDelete(null)} /> : null}
    </div>
  );
}

function GanttRow(props: { task: TaskV2; steps: TaskV2[]; relation: string; columns: GanttColumn[]; rangeStart: string; rangeEnd: string; selected: boolean; onClick: () => void; onContextMenu: (x: number, y: number) => void }) {
  const { task, columns } = props;
  const start = task.start < props.rangeStart ? props.rangeStart : task.start;
  const end = task.end > props.rangeEnd ? props.rangeEnd : task.end;
  let startCol = -1; let endCol = -1;
  columns.forEach((column, i) => {
    if (startCol === -1 && start <= column.end) startCol = i;
    if (end <= column.end && endCol === -1) endCol = i;
  });
  if (startCol === -1) startCol = 0;
  if (endCol === -1) endCol = columns.length - 1;
  const overdue = isOverdue(task.end, task.status);
  const color = task.status === "已完成" ? "var(--success)" : task.status === "推进中" ? "var(--accent)" : "var(--text-secondary)";
  const span = endCol - startCol + 1;
  const context = (event: React.MouseEvent<HTMLElement>) => { event.preventDefault(); props.onContextMenu(event.clientX, event.clientY); };
  const keyboardContext = (event: React.KeyboardEvent<HTMLElement>) => {
    if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) {
      event.preventDefault(); const rect = event.currentTarget.getBoundingClientRect(); props.onContextMenu(rect.x, rect.bottom);
    }
  };

  return (
    <>
      <button type="button" data-task-id={task.id} aria-label={`查看任务：${task.title}`} className={`v2-gantt-task${props.selected ? " selected" : ""}`} onClick={props.onClick} onKeyDown={keyboardContext} onContextMenu={context}>
        <span className="v2-gantt-task-copy"><span className={`v2-gantt-task-title${task.status === "已完成" ? " done" : ""}`}>{task.title}</span>{props.relation ? <span className="v2-gantt-relation">{props.relation}</span> : null}</span>
        {overdue ? <span className="v2-gantt-overdue-dot" aria-label="已逾期" /> : null}
      </button>
      {columns.map((column, i) => (
        <div key={i} className={`v2-gantt-cell${column.isToday ? " today" : ""}`} onClick={props.onClick} onContextMenu={context}>
          {i === startCol ? (
            <button type="button" data-task-id={task.id} aria-label={`查看时间轴任务：${task.title}`} className="v2-gantt-bar" onKeyDown={keyboardContext} style={{ background: `color-mix(in srgb, ${color} 10%, transparent)`, color: task.status === "推进中" ? "var(--accent-deep)" : "var(--text-secondary)", width: `calc(${span * 100}% + ${span - 1}px - 4px)` }}>
              <span className="v2-gantt-bar-label">{props.steps.length > 0 && span >= 3 ? `${props.steps.filter(step => step.status === "已完成").length} / ${props.steps.length} · ` : ""}{task.status}</span>
            </button>
          ) : null}
        </div>
      ))}
    </>
  );
}

function priorityWeight(task: TaskV2): number { return task.priority === "高" ? 0 : task.priority === "中" ? 1 : 2; }
