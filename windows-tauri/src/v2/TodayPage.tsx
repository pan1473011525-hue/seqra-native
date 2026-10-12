import { useMemo, useState } from "react";
import { CalendarDays, CalendarSync, ChevronLeft, ChevronRight, Flame, Folder, MoreHorizontal } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { addDays, isOverdue, lunarText, monthDay, overdueDays, parseDay, todayStr, weekdayNames } from "./dates";
import { priorityColor, spaceColor, statusColor } from "./theme";
import { ConfirmDialog, ContextMenu, EmptyState, ProgressBar, TagChip, type MenuItem } from "./ui";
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

  const focusTasks = useMemo(() => app.focusIds
    .map(id => app.data.tasks.find(t => t.id === id && !t.deletedAt && !t.parentTaskId))
    .filter((t): t is TaskV2 => !!t), [app.focusIds, app.data.tasks]);

  const dayTasks = useMemo(() => app.executionTasks
    .filter(t => t.start <= viewing && t.end >= viewing)
    .filter(t => !app.focusIds.includes(t.id))
    .sort((a, b) => priorityWeight(a) - priorityWeight(b) || a.end.localeCompare(b.end)), [app.executionTasks, viewing, app.focusIds]);

  const pending = dayTasks.filter(t => t.status !== "已完成");
  const done = dayTasks.filter(t => t.status === "已完成");
  const activeFocus = focusTasks.filter(t => t.status !== "已完成");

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
            <DateField compact value={viewing} onChange={app.setTodayDate} />
            <span className="v2-lunar-date">{weekdayNames[dateObj.getDay()]} · 农历{lunarText(viewing)}</span>
            <button type="button" className="v2-nav-btn" onClick={() => app.setTodayDate(addDays(viewing, 1))} aria-label="后一天"><ChevronRight size={14} /></button>
          </div>
          <button type="button" className="v2-btn v2-btn-secondary" onClick={() => void app.inheritFocus()}><CalendarSync size={14} />继承重点</button>
        </div>
        {!isToday ? <button type="button" className="v2-back-today" onClick={() => app.setTodayDate(today)}>回到今天</button> : null}

        {focusTasks.length === 0 ? (
          <EmptyState icon={<Flame size={28} />} title="这一天还没有重点任务" detail="可继承前一天，或在任务上右键设为今日重点" />
        ) : (
          <div className="v2-focus-list">
            {focusTasks.map(task => <FocusCard key={task.id} task={task} onMenu={openMenu(task)} />)}
          </div>
        )}

        <div className="v2-section-head">
          <h2>接下来</h2>
          <span className="v2-section-count">{pending.length}</span><button className="v2-see-all" onClick={() => app.navigate("task")}>查看全部 <ChevronRight size={13} /></button>
        </div>
        {pending.length === 0 && done.length === 0 ? <div className="v2-day-empty">这一天没有安排任务。</div> : (
          <div className="v2-task-list">
            {pending.map(task => {
              const space = app.spaceById(task.spaceId);
              return <TaskRow key={task.id} task={task} chipLabel={space?.name} chipColor={space ? spaceColor(app.spaceIndex(space.id)) : undefined}
                selected={app.selectedTaskId === task.id} onClick={() => app.selectTask(task.id)}
                onToggle={() => void app.toggleTaskDone(task)} onContextMenu={openMenu(task)} />;
            })}
            {done.length > 0 ? (
              <>
                <button type="button" className="v2-collapse-toggle" onClick={() => setDoneOpen(v => !v)}>已完成 {done.length} {doneOpen ? "▾" : "▸"}</button>
                {doneOpen ? done.map(task => {
                  const space = app.spaceById(task.spaceId);
                  return <TaskRow key={task.id} task={task} chipLabel={space?.name} chipColor={space ? spaceColor(app.spaceIndex(space.id)) : undefined}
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

function FocusCard(props: { task: TaskV2; onMenu: (x: number, y: number) => void }) {
  const app = useApp();
  const task = props.task;
  const space = app.spaceById(task.spaceId);
  const steps = app.stepsOf(task.id);
  const stepsDone = steps.filter(s => s.status === "已完成").length;
  const done = task.status === "已完成";
  const overdue = isOverdue(task.end, task.status);
  const sameDay = task.start === task.end;
  const branch = app.branchById(task.spaceModuleId);
  return (
    <article className="v2-focus-card" data-task-id={task.id} tabIndex={0} role="button" aria-label={`查看任务：${task.title}`}
      onClick={event => { event.currentTarget.focus(); app.selectTask(task.id); }}
      onKeyDown={event => { if (event.target === event.currentTarget && (event.key === "Enter" || event.key === " ")) { event.preventDefault(); app.selectTask(task.id); } }}
      onContextMenu={event => { event.preventDefault(); props.onMenu(event.clientX, event.clientY); }}>
      <div className="v2-focus-top">
        <span className="v2-status-chip" style={{ color: statusColor(task.status), background: `color-mix(in srgb, ${statusColor(task.status)} 12%, transparent)` }}>{task.status}</span>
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
