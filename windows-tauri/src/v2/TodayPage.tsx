import { useMemo, useState } from "react";
import { CalendarDays, ChevronLeft, ChevronRight, Flame } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { addDays, isOverdue, lunarText, monthDay, overdueDays, parseDay, todayStr, weekdayNames } from "./dates";
import { priorityColor, spaceColor, statusColor } from "./theme";
import { ConfirmDialog, ContextMenu, EmptyState, ProgressBar, StatCard, TagChip, type MenuItem } from "./ui";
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

  const stats = useMemo(() => weekStats(app.executionTasks), [app.executionTasks]);
  const dateObj = parseDay(viewing);

  const openMenu = (task: TaskV2) => (x: number, y: number) => setMenu({ task, x, y });
  const menuItems = (task: TaskV2): MenuItem[] => [
    { label: app.focusIds.includes(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
    { label: "编辑", onSelect: () => app.selectTask(task.id) },
    { label: "移到回收站", danger: true, onSelect: () => setPendingDelete(task) },
  ];

  return (
    <div className="v2-page v2-today">
      <div className="v2-page-inner">
        <div className="v2-today-title-row">
          <h1 className="v2-today-title">今日重点 <Flame size={20} className="v2-flame" /></h1>
          {activeFocus.length > 0 ? <span className="v2-active-pill">进行中</span> : null}
          <span className="v2-today-date">{monthDay(viewing)} · {weekdayNames[dateObj.getDay()]} · 农历{lunarText(viewing)}</span>
        </div>

        <div className="v2-day-nav">
          <button type="button" className="v2-nav-btn" onClick={() => app.setTodayDate(addDays(viewing, -1))} aria-label="前一天"><ChevronLeft size={14} /></button>
          <button type="button" className="v2-nav-btn" onClick={() => app.setTodayDate(addDays(viewing, 1))} aria-label="后一天"><ChevronRight size={14} /></button>
          <CalendarDays size={14} className="v2-day-nav-icon" />
          <span className="v2-day-nav-text">{isToday ? `今天，${monthDay(viewing)} ${weekdayNames[dateObj.getDay()]}` : `${monthDay(viewing)} ${weekdayNames[dateObj.getDay()]}`}</span>
          {!isToday ? <button type="button" className="v2-back-today" onClick={() => app.setTodayDate(today)}>回到今天</button> : null}
        </div>

        {focusTasks.length === 0 ? (
          <EmptyState icon={<Flame size={28} />} title="这一天还没有重点任务" detail="在任务上右键 → 设为今日重点" />
        ) : (
          <div className="v2-focus-list">
            {focusTasks.map(task => <FocusCard key={task.id} task={task} onMenu={openMenu(task)} />)}
          </div>
        )}

        <div className="v2-section-head">
          <h2>{isToday ? "今日任务" : "当日任务"}</h2>
          <span className="v2-section-count">{pending.length}</span>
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

        <div className="v2-section-head"><h2>本周推进</h2></div>
        <div className="v2-stat-grid">
          <StatCard label="本周完成率" value={`${stats.rate}%`} trend={stats.rateTrend} trendKind={stats.rateTrendKind} bars={stats.donePerDay} barColor="var(--accent)" />
          <StatCard label="完成任务" value={`${stats.weekDone}/${stats.weekTotal}`} unit={` · 剩${stats.weekTotal - stats.weekDone}`} bars={stats.donePerDay} barColor="var(--warning)" />
          <StatCard label="今日完成" value={`${stats.todayDone}`} bars={stats.donePerDay} barColor="var(--success)" />
          {stats.streak > 0
            ? <StatCard label="连续专注" value={`${stats.streak}`} unit=" 天" trend="继续保持" trendKind="up" bars={stats.donePerDay} barColor="var(--accent)" />
            : <StatCard label="本周逾期" value={`${stats.weekOverdue}`} trend={stats.weekOverdue > 0 ? "需要尽快处理" : undefined} trendKind={stats.weekOverdue > 0 ? "warn" : "plain"} bars={stats.donePerDay} barColor="var(--danger)" />}
        </div>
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
  return (
    <div
      className={`v2-focus-card${app.selectedTaskId === task.id ? " selected" : ""}`}
      onClick={() => app.selectTask(task.id)}
      onContextMenu={event => { event.preventDefault(); props.onMenu(event.clientX, event.clientY); }}
    >
      <div className="v2-focus-main">
        <TaskCheckbox task={task} size={22} onToggle={() => void app.toggleTaskDone(task)} />
        <div className="v2-focus-text">
          <div className={`v2-focus-title${done ? " done" : ""}`}>{task.title}</div>
          {space ? <TagChip label={space.name} color={spaceColor(app.spaceIndex(space.id))} /> : null}
          {task.note ? <div className="v2-focus-note">{task.note}</div> : null}
        </div>
      </div>
      <div className="v2-focus-side">
        <span className="v2-status-chip" style={{ color: statusColor(task.status), background: `color-mix(in srgb, ${statusColor(task.status)} 14%, transparent)` }}>{task.status}</span>
        <span className="v2-focus-priority" style={{ color: priorityColor(task.priority) }}><span className="v2-dot" style={{ background: priorityColor(task.priority) }} />{task.priority}优先级</span>
        <span className="v2-focus-dates">{sameDay ? monthDay(task.start) : `${monthDay(task.start)}–${monthDay(task.end)}`}</span>
        {steps.length > 0 ? (
          <span className="v2-focus-steps">{stepsDone}/{steps.length}<span className="v2-focus-steps-bar"><ProgressBar value={stepsDone / steps.length} height={4} /></span></span>
        ) : null}
        {overdue ? <span className="v2-focus-overdue">已逾期 {overdueDays(task.end)} 天</span> : null}
      </div>
    </div>
  );
}

function weekStats(tasks: TaskV2[]) {
  const today = todayStr();
  const weekStart = addDays(today, -((parseDay(today).getDay() + 6) % 7));
  const weekEnd = addDays(weekStart, 6);
  const prevStart = addDays(weekStart, -7); const prevEnd = addDays(weekStart, -1);
  const inWeek = tasks.filter(t => t.start <= weekEnd && t.end >= weekStart);
  const inPrev = tasks.filter(t => t.start <= prevEnd && t.end >= prevStart);
  const weekDone = inWeek.filter(t => t.status === "已完成").length;
  const prevRate = inPrev.length ? inPrev.filter(t => t.status === "已完成").length / inPrev.length : 0;
  const rate = inWeek.length ? weekDone / inWeek.length : 0;
  const diff = Math.round((rate - prevRate) * 100);
  const donePerDay = Array.from({ length: 7 }, (_, i) => {
    const day = addDays(weekStart, i);
    return tasks.filter(t => t.status === "已完成" && (t.updatedAt ?? "").slice(0, 10) === day).length;
  });
  let streak = 0;
  for (let i = 0; i < 60; i++) {
    const day = addDays(today, -i);
    if (tasks.some(t => t.status === "已完成" && (t.updatedAt ?? "").slice(0, 10) === day)) streak++;
    else if (i > 0) break;
    else continue;
  }
  const todayDone = tasks.filter(t => t.status === "已完成" && (t.updatedAt ?? "").slice(0, 10) === today).length;
  const weekOverdue = inWeek.filter(t => isOverdue(t.end, t.status)).length;
  return {
    rate: Math.round(rate * 100),
    rateTrend: `${diff >= 0 ? "较上周 +" : "较上周 "}${diff}%`,
    rateTrendKind: (diff >= 0 ? "up" : "down") as "up" | "down",
    weekDone, weekTotal: inWeek.length, todayDone, streak, weekOverdue, donePerDay,
  };
}
