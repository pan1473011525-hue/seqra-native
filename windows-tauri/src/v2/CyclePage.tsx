import { useMemo, useState } from "react";
import { CalendarDays, ChevronLeft, ChevronRight } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { addDays, cycleRange, endOfMonth, isCurrentCycle, isOverdue, monthDaySlash, parseDay, shiftCycle, startOfMonth, startOfWeek, todayStr, weekdayShort, type CycleMode } from "./dates";
import { statusColor } from "./theme";
import { ConfirmDialog, ContextMenu, Segmented, StatCard, type MenuItem } from "./ui";

const modeLabels: { value: CycleMode; label: string }[] = [
  { value: "week", label: "周视图" },
  { value: "month", label: "月视图" },
  { value: "quarter", label: "季度视图" },
];
const backLabels: Record<CycleMode, string> = { week: "本周", month: "本月", quarter: "本季" };
type StatusFilter = "all" | "pending" | "done";

interface GanttColumn { start: string; end: string; label: string; sub?: string; isToday: boolean; }

export function CyclePage() {
  const app = useApp();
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
      .filter(t => filter === "all" || (filter === "done" ? t.status === "已完成" : t.status !== "已完成"));
    return filtered.sort((a, b) => a.start.localeCompare(b.start) || priorityWeight(a) - priorityWeight(b));
  }, [app.executionTasks, range.start, range.end, filter]);

  const allInRange = useMemo(() => app.executionTasks.filter(t => t.start <= range.end && t.end >= range.start), [app.executionTasks, range.start, range.end]);
  const stats = useMemo(() => {
    const done = allInRange.filter(t => t.status === "已完成").length;
    const overdue = allInRange.filter(t => isOverdue(t.end, t.status)).length;
    const prevAnchor = shiftCycle(mode, anchor, -1);
    const prev = cycleRange(mode, prevAnchor);
    const prevTasks = app.executionTasks.filter(t => t.start <= prev.end && t.end >= prev.start);
    const prevRate = prevTasks.length ? prevTasks.filter(t => t.status === "已完成").length / prevTasks.length : 0;
    const rate = allInRange.length ? done / allInRange.length : 0;
    const diff = Math.round((rate - prevRate) * 100);
    const bars = distribution(app.executionTasks, range.start, range.end, mode);
    return { done, total: allInRange.length, overdue, rate: Math.round(rate * 100), diff, bars };
  }, [allInRange, app.executionTasks, mode, anchor, range.start, range.end]);

  const columns = useMemo(() => buildColumns(mode, anchor), [mode, anchor]);

  const menuItems = (task: TaskV2): MenuItem[] => [
    { label: app.isFocus(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
    { label: "移到回收站", danger: true, onSelect: () => setPendingDelete(task) },
  ];

  return (
    <div className="v2-page v2-cycle-page">
      <div className="v2-cycle-controls">
        <div className="v2-cycle-controls-row">
          <Segmented options={modeLabels} value={mode} onChange={app.setCycleMode} />
          <Segmented options={[{ value: "all", label: "全部" }, { value: "pending", label: "未完成" }, { value: "done", label: "已完成" }]} value={filter} onChange={setFilter} />
        </div>
        <div className="v2-cycle-controls-row">
          <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, -1))} aria-label="上一期"><ChevronLeft size={14} /></button>
          <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, 1))} aria-label="下一期"><ChevronRight size={14} /></button>
          <CalendarDays size={14} className="v2-day-nav-icon" />
          <span className="v2-cycle-range">{range.label}</span>
          {!current ? <button type="button" className="v2-back-today" onClick={() => app.setCycleAnchor(todayStr())}>{backLabels[mode]}</button> : null}
        </div>
        <div className="v2-stat-grid">
          <StatCard label="本期目标进度" value={`${stats.rate}`} unit="%" trend={`较上期 ${stats.diff >= 0 ? "+" : ""}${stats.diff}%`} trendKind={stats.diff >= 0 ? "up" : "down"} bars={stats.bars} barColor="var(--accent)" />
          <StatCard label="完成任务" value={`${stats.done}/${stats.total}`} unit={` · 剩${stats.total - stats.done}`} bars={stats.bars} barColor="var(--warning)" />
          <StatCard label="本期任务总数" value={`${stats.total}`} bars={stats.bars} barColor="var(--info)" />
          <StatCard label="逾期" value={`${stats.overdue}`} trend={stats.overdue > 0 ? "需要尽快处理" : undefined} trendKind={stats.overdue > 0 ? "warn" : "plain"} bars={stats.bars} barColor="var(--danger)" />
        </div>
      </div>

      <div className="v2-gantt-card">
        {tasks.length === 0 ? (
          <div className="v2-gantt-empty">{allInRange.length === 0 ? "本周期暂无任务" : "当前筛选条件下暂无任务"}</div>
        ) : (
          <div className="v2-gantt" style={{ gridTemplateColumns: `200px repeat(${columns.length}, 1fr)` }}>
            <div className="v2-gantt-corner">任务</div>
            {columns.map((column, i) => (
              <div key={i} className={`v2-gantt-scale${column.isToday ? " today" : ""}`}>
                {column.sub ? <span className="v2-gantt-scale-sub">{column.sub}</span> : null}
                <span className="v2-gantt-scale-label">{column.label}</span>
              </div>
            ))}
            {tasks.map(task => (
              <GanttRow key={task.id} task={task} columns={columns} rangeStart={range.start} rangeEnd={range.end}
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

function GanttRow(props: { task: TaskV2; columns: GanttColumn[]; rangeStart: string; rangeEnd: string; selected: boolean; onClick: () => void; onContextMenu: (x: number, y: number) => void }) {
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
  const color = statusColor(task.status);
  const span = endCol - startCol + 1;
  const showLabel = span >= 2 || (100 / columns.length) * span > 8;

  return (
    <>
      <div className={`v2-gantt-task${props.selected ? " selected" : ""}`} onClick={props.onClick}
        onContextMenu={event => { event.preventDefault(); props.onContextMenu(event.clientX, event.clientY); }}>
        {overdue ? <span className="v2-gantt-overdue-dot" /> : null}
        <span className={`v2-gantt-task-title${task.status === "已完成" ? " done" : ""}`}>{task.title}</span>
      </div>
      {columns.map((column, i) => (
        <div key={i} className={`v2-gantt-cell${column.isToday ? " today" : ""}`} onClick={props.onClick}>
          {i === startCol ? (
            <div className="v2-gantt-bar" style={{ background: color, gridColumn: undefined, width: `calc(${span * 100}% + ${span - 1}px)` }}>
              {showLabel ? <span className="v2-gantt-bar-label">{task.title}</span> : null}
            </div>
          ) : null}
        </div>
      ))}
    </>
  );
}

function buildColumns(mode: CycleMode, anchor: string): GanttColumn[] {
  const today = todayStr();
  if (mode === "week") {
    const start = startOfWeek(anchor);
    return Array.from({ length: 7 }, (_, i) => {
      const day = addDays(start, i);
      const d = parseDay(day);
      return { start: day, end: day, label: `${d.getMonth() + 1}/${d.getDate()}`, sub: weekdayShort[(d.getDay() + 6) % 7], isToday: day === today };
    });
  }
  if (mode === "month") {
    const monthStart = startOfMonth(anchor);
    const monthEnd = endOfMonth(anchor);
    const firstWeek = startOfWeek(monthStart);
    const columns: GanttColumn[] = [];
    for (let cursor = firstWeek; cursor <= monthEnd; cursor = addDays(cursor, 7)) {
      const weekEnd = addDays(cursor, 6);
      const start = cursor < monthStart ? monthStart : cursor;
      const end = weekEnd > monthEnd ? monthEnd : weekEnd;
      columns.push({ start, end, label: monthDaySlash(start), isToday: today >= start && today <= end });
    }
    return columns;
  }
  const quarterStart = cycleRange("quarter", anchor).start;
  const columns: GanttColumn[] = [];
  let cursor = startOfWeek(quarterStart);
  for (let i = 0; i < 13; i++) {
    const end = addDays(cursor, 6);
    columns.push({ start: cursor, end, label: monthDaySlash(cursor), isToday: today >= cursor && today <= end });
    cursor = addDays(cursor, 7);
  }
  return columns;
}

function distribution(tasks: TaskV2[], start: string, end: string, mode: CycleMode): number[] {
  const buckets = mode === "week" ? 7 : mode === "month" ? 5 : 6;
  const total = Math.round((parseDay(end).getTime() - parseDay(start).getTime()) / 86400000) + 1;
  return Array.from({ length: buckets }, (_, i) => {
    const bucketStart = addDays(start, Math.floor((i * total) / buckets));
    const bucketEnd = addDays(start, Math.floor(((i + 1) * total) / buckets) - 1);
    return tasks.filter(t => t.status === "已完成" && (t.updatedAt ?? "").slice(0, 10) >= bucketStart && (t.updatedAt ?? "").slice(0, 10) <= bucketEnd).length;
  });
}

function priorityWeight(task: TaskV2): number { return task.priority === "高" ? 0 : task.priority === "中" ? 1 : 2; }
