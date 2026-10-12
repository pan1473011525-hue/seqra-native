import { useMemo, useRef, useState } from "react";
import { CalendarDays, CalendarSync, ChevronLeft, ChevronRight, Flame, Folder, MoreHorizontal } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { addDays, isOverdue, lunarText, monthDay, parseDay, todayStr, weekdayNames } from "./dates";
import { statusColor } from "./theme";
import { ConfirmDialog, ContextMenu, EmptyState, ProgressBar, type MenuItem } from "./ui";
import { DateField } from "./fields";
import { TaskCheckbox, TaskRow } from "./TaskRow";

export function TodayPage() {
  const app = useApp();
  const today = todayStr();
  const viewing = app.todayDate;
  const isToday = viewing === today;
  const [menu, setMenu] = useState<{ task: TaskV2; x: number; y: number } | null>(null);
  const [pendingDelete, setPendingDelete] = useState<TaskV2 | null>(null);
  const [doneOpen, setDoneOpen] = useState(false);
  const [draggedFocus, setDraggedFocus] = useState<string | null>(null);
  const [dropTarget, setDropTarget] = useState<{ id: string; before: boolean } | null>(null);
  const suppressClick = useRef(false);

  const focusTasks = useMemo(() => app.focusIds
    .map(id => app.data.tasks.find(t => t.id === id && !t.deletedAt && !t.parentTaskId))
    .filter((t): t is TaskV2 => !!t), [app.focusIds, app.data.tasks]);

  const dayTasks = useMemo(() => app.executionTasks
    .filter(t => t.start <= viewing && t.end >= viewing)
    .filter(t => !app.focusIds.includes(t.id))
    .sort((a, b) => priorityWeight(a) - priorityWeight(b) || a.end.localeCompare(b.end)), [app.executionTasks, viewing, app.focusIds]);

  const pending = dayTasks.filter(t => t.status !== "已完成");
  const done = dayTasks.filter(t => t.status === "已完成");

  const reorderFocus = async (sourceId: string, targetId: string, before: boolean) => {
    if (sourceId === targetId) return;
    const ids = focusTasks.map(task => task.id).filter(id => id !== sourceId);
    const targetIndex = ids.indexOf(targetId);
    if (targetIndex < 0) return;
    ids.splice(targetIndex + (before ? 0 : 1), 0, sourceId);
    await app.reorderFocus(ids);
  };
  const keyboardMove = (taskId: string, direction: -1 | 1) => {
    const index = focusTasks.findIndex(task => task.id === taskId);
    const target = focusTasks[index + direction];
    if (target) void reorderFocus(taskId, target.id, direction < 0);
  };
  const endFocusDrag = () => {
    setDraggedFocus(null); setDropTarget(null);
    window.setTimeout(() => { suppressClick.current = false; }, 100);
  };

  const dateObj = parseDay(viewing);

  const openMenu = (task: TaskV2) => (x: number, y: number) => setMenu({ task, x, y });
  const menuItems = (task: TaskV2): MenuItem[] => [
    { label: app.focusIds.includes(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
    { label: "编辑", onSelect: () => window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: task.id })) },
    { label: "移到回收站", danger: true, onSelect: () => setPendingDelete(task) },
  ];

  return (
    <div className="v2-page v2-today">
      <div className="v2-page-inner">
        <div className="v2-today-toolbar">
          <div className="v2-section-head"><h2>今日重点</h2><span className="v2-section-count">{focusTasks.length} 项</span></div>
          <div className="v2-day-nav">
            <button type="button" className="v2-nav-btn" onClick={() => app.setTodayDate(addDays(viewing, -1))} aria-label="前一天"><ChevronLeft size={14} /></button>
            <div className={`v2-day-date${isToday ? " is-today" : ""}`}>
              <DateField iconOnly value={viewing} onChange={app.setTodayDate} />
              <button type="button" className="v2-date-return" aria-label="回到今天" title="回到今天" onClick={() => app.setTodayDate(todayStr())}>
                {monthDay(viewing)} <span className="v2-lunar-date">· {weekdayNames[dateObj.getDay()]} · 农历{lunarText(viewing)}</span>
              </button>
            </div>
            <button type="button" className="v2-nav-btn" onClick={() => app.setTodayDate(addDays(viewing, 1))} aria-label="后一天"><ChevronRight size={14} /></button>
          </div>
          <button type="button" className="v2-btn v2-btn-secondary" onClick={() => void app.inheritFocus()}><CalendarSync size={14} />继承重点</button>
        </div>

        {focusTasks.length === 0 ? (
          <EmptyState icon={<Flame size={28} />} title="这一天还没有重点任务" detail="可继承前一天，或在任务上右键设为今日重点" />
        ) : (
          <div className="v2-focus-list">
            <span id="v2-focus-reorder-help" className="v2-reorder-help">可拖动排序。使用 Alt 加上、下方向键调整顺序。</span>
            {focusTasks.map(task => <FocusCard key={task.id} task={task} onMenu={openMenu(task)}
              suppressClick={() => suppressClick.current}
              onMove={direction => keyboardMove(task.id, direction)}
              dropSide={dropTarget?.id === task.id ? dropTarget.before ? "before" : "after" : null}
              onDragStart={event => { setDraggedFocus(task.id); suppressClick.current = true; event.dataTransfer.effectAllowed = "move"; event.dataTransfer.setData("application/x-seqra-focus-task", task.id); }}
              onDragOver={event => { if (!draggedFocus || draggedFocus === task.id) return; event.preventDefault(); event.dataTransfer.dropEffect = "move"; const rect = event.currentTarget.getBoundingClientRect(); setDropTarget({ id: task.id, before: event.clientX < rect.x + rect.width / 2 }); }}
              onDrop={event => { event.preventDefault(); if (draggedFocus && dropTarget?.id === task.id) void reorderFocus(draggedFocus, task.id, dropTarget.before); endFocusDrag(); }}
              onDragEnd={endFocusDrag} />)}
          </div>
        )}

        <div className="v2-section-head">
          <h2>接下来</h2>
          <span className="v2-section-count">{pending.length + done.length}</span><button className="v2-see-all" onClick={() => app.navigate("task")}>查看全部 <ChevronRight size={13} /></button>
        </div>
        {pending.length === 0 && done.length === 0 ? <div className="v2-day-empty">这一天没有安排任务。</div> : (
          <div className="v2-task-list">
            {pending.map(task => {
              const space = app.spaceById(task.spaceId);
              return <TaskRow key={task.id} task={task} relationLabel={[space?.name, app.branchById(task.spaceModuleId)?.name].filter(Boolean).join(" / ")} dateText={monthDay(task.end)}
                selected={app.selectedTaskId === task.id} onClick={() => app.selectTask(task.id)}
                onToggle={() => void app.toggleTaskDone(task)} onContextMenu={openMenu(task)} />;
            })}
            {done.length > 0 ? (
              <>
                <button type="button" className="v2-collapse-toggle" aria-expanded={doneOpen} onClick={() => setDoneOpen(v => !v)}>已完成 {done.length} {doneOpen ? "▾" : "▸"}</button>
                {doneOpen ? done.map(task => {
                  const space = app.spaceById(task.spaceId);
                  return <TaskRow key={task.id} task={task} relationLabel={[space?.name, app.branchById(task.spaceModuleId)?.name].filter(Boolean).join(" / ")} dateText={monthDay(task.end)}
                    selected={app.selectedTaskId === task.id} onClick={() => app.selectTask(task.id)}
                    onToggle={() => void app.toggleTaskDone(task)} onContextMenu={openMenu(task)} />;
                }) : null}
              </>
            ) : null}
          </div>
        )}
      </div>
      {menu ? <ContextMenu x={menu.x} y={menu.y} items={menuItems(menu.task)} onClose={() => setMenu(null)} /> : null}
      {pendingDelete ? <ConfirmDialog title="移到回收站" message={`「${pendingDelete.title}」将保留 15 天，随后自动彻底删除。`} confirmLabel="移入回收站" danger onConfirm={() => { void app.softDeleteTask(pendingDelete); setPendingDelete(null); }} onCancel={() => setPendingDelete(null)} /> : null}
    </div>
  );
}
function priorityWeight(task: TaskV2): number { return task.priority === "高" ? 0 : task.priority === "中" ? 1 : 2; }

function FocusCard(props: { task: TaskV2; onMenu: (x: number, y: number) => void;
  suppressClick: () => boolean; onMove: (direction: -1 | 1) => void; dropSide: "before" | "after" | null;
  onDragStart: (event: React.DragEvent<HTMLElement>) => void; onDragOver: (event: React.DragEvent<HTMLElement>) => void;
  onDrop: (event: React.DragEvent<HTMLElement>) => void; onDragEnd: () => void;
}) {
  const app = useApp();
  const task = props.task;
  const space = app.spaceById(task.spaceId);
  const steps = app.stepsOf(task.id);
  const stepsDone = steps.filter(s => s.status === "已完成").length;
  const done = task.status === "已完成";
  const overdue = isOverdue(task.end, task.status);
  const branch = app.branchById(task.spaceModuleId);
  return (
    <article className={`v2-focus-card${props.dropSide ? ` drop-${props.dropSide}` : ""}`} data-task-id={task.id} tabIndex={0} role="button" aria-label={`查看任务：${task.title}`} aria-describedby="v2-focus-reorder-help"
      draggable onDragStart={props.onDragStart} onDragOver={props.onDragOver} onDrop={props.onDrop} onDragEnd={props.onDragEnd}
      onClick={event => { if (props.suppressClick()) return; event.currentTarget.focus(); app.selectTask(task.id); }}
      onKeyDown={event => {
        if (event.target !== event.currentTarget) return;
        if (event.altKey && (event.key === "ArrowUp" || event.key === "ArrowDown")) { event.preventDefault(); props.onMove(event.key === "ArrowUp" ? -1 : 1); }
        else if (event.key === "Enter" || event.key === " ") { event.preventDefault(); app.selectTask(task.id); }
        else if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) { event.preventDefault(); const rect = event.currentTarget.getBoundingClientRect(); props.onMenu(rect.x, rect.bottom); }
      }}
      onContextMenu={event => { event.preventDefault(); props.onMenu(event.clientX, event.clientY); }}>
      <div className="v2-focus-top">
        <span className="v2-status-chip" style={{ color: task.status === "推进中" ? "var(--accent-deep)" : task.status === "待开始" ? "var(--text-secondary)" : statusColor(task.status), background: task.status === "推进中" ? "var(--accent-soft)" : `color-mix(in srgb, ${task.status === "待开始" ? "var(--text-secondary)" : statusColor(task.status)} 12%, transparent)` }}>{task.status}</span>
        <button className="v2-icon-btn" aria-label={`更多操作：${task.title}`} onClick={event => { event.stopPropagation(); const r = event.currentTarget.getBoundingClientRect(); props.onMenu(r.x, r.bottom); }}><MoreHorizontal size={17} /></button>
      </div>
      <div className="v2-focus-title-row"><h3 className={`v2-focus-title${done ? " done" : ""}`}>{task.title}</h3><TaskCheckbox task={task} size={20} onToggle={() => void app.toggleTaskDone(task)} /></div>
      <div className="v2-focus-note">{task.note || "暂无备注"}</div>
      {steps.length > 0 ? <div className="v2-focus-progress"><ProgressBar value={stepsDone / steps.length} height={3} /><span>{stepsDone} / {steps.length}</span></div> : <div className="v2-focus-progress" />}
      <footer className="v2-focus-footer">
        <span><Folder size={15} />{space ? `${space.name}${branch ? ` / ${branch.name}` : ""}` : "暂不分类"}</span>
        <span className={overdue ? "overdue" : ""}><CalendarDays size={15} />{monthDay(task.end)}</span>
        <span className="v2-focus-details">查看详情 <ChevronRight size={14} /></span>
      </footer>
    </article>
  );
}
