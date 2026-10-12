import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronLeft, ChevronRight, X } from "lucide-react";
import { useApp } from "./store";
import { cycleRange, isCurrentCycle, isOverdue, monthDay, shiftCycle, todayStr, type CycleMode } from "./dates";
import { noteColors, spaceColor, statusColor } from "./theme";
import { ContextMenu, PrimaryButton, ProgressBar, SecondaryButton, Segmented, StatCard } from "./ui";
import { WorkSummaryPanel } from "./WorkSummaryPanel";
import type { SummaryHistoryEntry } from "../services/workSummary";
import type { TaskV2 } from "../domain/plannerV2";
import type { TaskStatus } from "../types";
import "./data.css";

const statusRows: { status: TaskStatus; tint: string }[] = [
  { status: "待开始", tint: "var(--data-todo)" },
  { status: "规划中", tint: "var(--data-planning)" },
  { status: "推进中", tint: "var(--accent)" },
  { status: "已完成", tint: "var(--success)" },
];
type MetricKind = "total" | "done" | "progress" | "overdue";
const metricTitles: Record<MetricKind, string> = { total: "任务总数", done: "已完成任务", progress: "完成率明细", overdue: "逾期任务" };
const metricColors: Record<MetricKind, string> = { total: "var(--info)", done: "var(--success)", progress: "var(--accent)", overdue: "var(--danger)" };

const modeLabels: { value: CycleMode; label: string }[] = [
  { value: "week", label: "本周" },
  { value: "month", label: "本月" },
  { value: "quarter", label: "本季度" },
];

export function DataPage() {
  const app = useApp();
  const mode = app.cycleMode;
  const anchor = app.cycleAnchor;
  const range = cycleRange(mode, anchor);
  const current = isCurrentCycle(mode, anchor);
  const pageRef = useRef<HTMLDivElement>(null);
  const [showsSummary, setShowsSummary] = useState(false);
  const [requestedHistoryID, setRequestedHistoryID] = useState<string>();
  useEffect(() => { pageRef.current?.scrollTo({ top: 0 }); }, [showsSummary, range.start, range.end]);
  const [popoverKind, setPopoverKind] = useState<MetricKind | null>(null);

  const tasks = useMemo(() => app.executionTasks.filter(t => t.start <= range.end && t.end >= range.start), [app.executionTasks, range.start, range.end]);
  const done = tasks.filter(t => t.status === "已完成");
  const overdue = tasks.filter(t => isOverdue(t.end, t.status));
  const rate = tasks.length ? done.length / tasks.length : 0;
  const spaces = app.data.spaces.filter(s => !s.deletedAt);

  const openHistory = (entry: SummaryHistoryEntry) => {
    const days = (new Date(entry.end).getTime() - new Date(entry.start).getTime()) / 86400000;
    app.setCycleMode(days < 9 ? "week" : days < 35 ? "month" : "quarter");
    app.setCycleAnchor(entry.start); setRequestedHistoryID(entry.id);
  };

  return (
    <div className="v2-page v2-data-page" ref={pageRef}><div className="v2-page-inner">
      <div className="v2-data-controls">
        <Segmented options={modeLabels} value={mode} onChange={value => { setRequestedHistoryID(undefined); app.setCycleMode(value); }} />
        <div className="v2-data-range">
          <button type="button" className="v2-nav-btn" onClick={() => { setRequestedHistoryID(undefined); app.setCycleAnchor(shiftCycle(mode, anchor, -1)); }} aria-label="上一期"><ChevronLeft size={14} /></button>
          <span className="v2-cycle-range">{range.label}</span>
          <button type="button" className="v2-nav-btn" onClick={() => { setRequestedHistoryID(undefined); app.setCycleAnchor(shiftCycle(mode, anchor, 1)); }} aria-label="下一期"><ChevronRight size={14} /></button>
        </div>
        <button type="button" className="v2-back-today" onClick={() => { setRequestedHistoryID(undefined); app.setCycleAnchor(todayStr()); }} disabled={current}>回到本期</button>
      </div>

      {!showsSummary ? <>
      <div className="v2-stat-grid v2-data-stat-grid">
        <StatCard label="任务总数" value={`${tasks.length}`} trend="点击查看任务" onClick={() => setPopoverKind("total")} />
        <StatCard label="已完成" value={`${done.length}`} trend="点击查看任务" onClick={() => setPopoverKind("done")} />
        <StatCard label="完成率" value={`${Math.round(rate * 100)}`} unit="%" trend={`${done.length} / ${tasks.length} 项任务`} onClick={() => setPopoverKind("progress")} />
        <StatCard label="逾期" value={`${overdue.length}`} trend={overdue.length > 0 ? "需要重新安排时间" : "无逾期"} trendKind="plain" onClick={() => setPopoverKind("overdue")} />
      </div>

      <div className="v2-data-content-grid">
      <div className="v2-panel-card v2-data-card">
        <h3 className="v2-context-heading">状态分布</h3>
        <div className="v2-data-status-list">
          {statusRows.map(({ status, tint }) => {
            const count = tasks.filter(task => task.status === status).length;
            return <div className="v2-data-status-row" key={status}>
              <span>{status}</span><ProgressBar value={tasks.length ? count / tasks.length : 0} tint={tint} height={8} />
              <span className="v2-data-status-count">{count}</span>
            </div>;
          })}
        </div>
      </div>

      <div className="v2-panel-card v2-data-card">
        <h3 className="v2-context-heading">空间进度</h3>
        {spaces.length === 0 ? <div className="v2-panel-empty">暂无空间</div> : spaces.map(space => {
          const spaceTasks = app.executionTasks.filter(t => t.spaceId === space.id);
          const spaceDone = spaceTasks.filter(t => t.status === "已完成").length;
          const spaceRate = spaceTasks.length ? spaceDone / spaceTasks.length : 0;
          return (
            <div key={space.id} className="v2-data-space-row">
              <span className="v2-dot" style={{ background: space.color || spaceColor(app.spaceIndex(space.id)) }} />
              <span className="v2-data-space-name">{space.name}</span>
              <ProgressBar value={spaceRate} tint={spaceRate === 1 && spaceTasks.length > 0 ? "var(--success)" : "var(--accent)"} />
              <span className="v2-data-space-count">{spaceDone}/{spaceTasks.length}</span>
            </div>
          );
        })}
      </div>

      </div>
      <div className="v2-data-summary-entry">
        <div><h3>工作总结</h3><p className="v2-summary-hint">把这段时间的推进，整理成一份清晰的记录。</p></div>
        <PrimaryButton onClick={() => setShowsSummary(true)}>查看总结</PrimaryButton>
      </div>
      </> : <>
        <div><SecondaryButton onClick={() => setShowsSummary(false)}>返回数据概览</SecondaryButton></div>
        <WorkSummaryPanel key={`${range.start}-${range.end}`} start={range.start} end={range.end}
          period={`${mode === "week" ? "本周" : mode === "month" ? "本月" : "本季度"}工作总结（${range.label}）`}
          requestedID={requestedHistoryID} onOpenHistory={openHistory} />
      </>}

      {popoverKind ? <MetricTaskPopover
        title={metricTitles[popoverKind]} color={metricColors[popoverKind]}
        tasks={[...(popoverKind === "done" ? done : popoverKind === "overdue" ? overdue : tasks)].sort((a, b) => a.end.localeCompare(b.end))}
        onClose={() => setPopoverKind(null)} /> : null}
    </div></div>
  );
}

function MetricTaskPopover(props: { title: string; color: string; tasks: TaskV2[]; onClose: () => void }) {
  const app = useApp();
  const dialogRef = useRef<HTMLDivElement>(null);
  const returnFocusRef = useRef<HTMLElement | null>(null);
  const lastRowRef = useRef<HTMLElement | null>(null);
  const singleClick = useRef<ReturnType<typeof setTimeout>>();
  const [menu, setMenu] = useState<{ task: TaskV2; x: number; y: number } | null>(null);
  const closeRef = useRef(props.onClose); closeRef.current = props.onClose;
  const cancelClick = () => { clearTimeout(singleClick.current); singleClick.current = undefined; };
  useEffect(() => {
    const dialog = dialogRef.current;
    if (document.activeElement instanceof HTMLElement && !dialog?.contains(document.activeElement)) returnFocusRef.current = document.activeElement;
    dialog?.querySelector<HTMLButtonElement>("button")?.focus();
    const keydown = (event: KeyboardEvent) => {
      const dialogs = document.querySelectorAll('[role="dialog"]');
      if (event.defaultPrevented || document.querySelector('[role="menu"]') || dialogs[dialogs.length - 1] !== dialog) return;
      if (event.key === "Escape") { event.preventDefault(); closeRef.current(); return; }
      if (event.key !== "Tab") return;
      const focusable = dialog?.querySelectorAll<HTMLButtonElement>("button:not([disabled])");
      if (!focusable?.length) return;
      const first = focusable[0], last = focusable[focusable.length - 1];
      if (event.shiftKey && (document.activeElement === first || document.activeElement === dialog)) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    };
    // The edit sheet is owned by Shell. Reclaim the selected row only after that
    // nested sheet (or detail) is gone, never while a later dialog/menu is open.
    const observer = new MutationObserver(() => {
      const dialogs = document.querySelectorAll('[role="dialog"]');
      if (dialogs[dialogs.length - 1] === dialog && !document.querySelector('[role="menu"]') && !dialog?.contains(document.activeElement)) {
        (lastRowRef.current?.isConnected ? lastRowRef.current : dialog?.querySelector<HTMLButtonElement>("button"))?.focus();
      }
    });
    observer.observe(document.body, { childList: true, subtree: true });
    window.addEventListener("keydown", keydown);
    return () => {
      cancelClick(); observer.disconnect(); window.removeEventListener("keydown", keydown);
      queueMicrotask(() => {
        const dialogs = document.querySelectorAll('[role="dialog"]'); const top = dialogs[dialogs.length - 1];
        if (!dialog?.isConnected && returnFocusRef.current?.isConnected && (!top || top.contains(returnFocusRef.current))) returnFocusRef.current.focus();
      });
    };
  }, []);
  const openTaskPage = (task: TaskV2) => { cancelClick(); app.navigate("task"); app.selectTask(task.id); props.onClose(); };
  const openMenu = (task: TaskV2, source: HTMLElement, x: number, y: number) => {
    cancelClick(); source.focus(); lastRowRef.current = source; setMenu({ task, x, y });
  };
  return <div className="v2-stat-popover-backdrop" onMouseDown={event => { if (event.target === event.currentTarget && !menu) props.onClose(); }}>
    <div ref={dialogRef} className="v2-stat-popover" role="dialog" aria-modal={!app.selectedTaskId} aria-label={props.title} tabIndex={-1}>
      <div className="v2-stat-popover-head v2-data-metric-heading">
        <span className="v2-dot" style={{ background: props.color }} /><span>{props.title}</span><span className="v2-data-metric-count">{props.tasks.length} 项</span>
        <button type="button" className="v2-icon-btn" aria-label="关闭" onClick={props.onClose}><X size={15} /></button>
      </div>
      <div className="v2-stat-popover-list">
        {props.tasks.length === 0 ? <div className="v2-panel-empty">无任务</div> : props.tasks.map(task => {
          const overdue = isOverdue(task.end, task.status);
          const spaceName = app.spaceById(task.spaceId)?.name ?? "暂不分类";
          const note = noteColors[task.noteColor] ?? noteColors.paper;
          return <button key={task.id} type="button" className="v2-stat-popover-row" data-task-id={task.id}
            style={{ background: `color-mix(in srgb, ${note.soft} 20%, transparent)` }}
            onClick={event => {
              cancelClick(); event.currentTarget.focus(); lastRowRef.current = event.currentTarget;
              if (event.detail === 0) app.selectTask(task.id);
              else if (event.detail === 1) singleClick.current = setTimeout(() => app.selectTask(task.id), 300);
            }}
            onDoubleClick={event => { event.preventDefault(); openTaskPage(task); }}
            onContextMenu={event => { event.preventDefault(); event.stopPropagation(); openMenu(task, event.currentTarget, event.clientX, event.clientY); }}
            onKeyDown={event => {
              if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) {
                event.preventDefault(); const rect = event.currentTarget.getBoundingClientRect(); openMenu(task, event.currentTarget, rect.left, rect.bottom);
              }
            }}>
              <span className="v2-dot" style={{ background: overdue ? "var(--danger)" : statusColor(task.status) }} />
              <span className="v2-data-metric-task">
                <span className="v2-stat-popover-title">{task.title}</span>
                <span className="v2-stat-popover-meta" style={overdue ? { color: "var(--danger)" } : undefined}>{spaceName} · 截止 {monthDay(task.end)} · {overdue ? "逾期" : task.status}</span>
              </span>
            </button>;
        })}
      </div>
    </div>
    {menu ? <ContextMenu x={menu.x} y={menu.y} onClose={() => setMenu(null)} items={[
      { label: "打开任务页", onSelect: () => openTaskPage(menu.task) },
      { label: "编辑任务", onSelect: () => { lastRowRef.current?.focus(); window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: menu.task.id })); } },
    ]} /> : null}
  </div>;
}
