import { useMemo, useState } from "react";
import { CalendarDays, ChevronLeft, ChevronRight, ClipboardCopy } from "lucide-react";
import { useApp } from "./store";
import { cycleRange, isCurrentCycle, isOverdue, shiftCycle, todayStr, type CycleMode } from "./dates";
import { priorityColor, semanticColors, spaceColor } from "./theme";
import { PrimaryButton, ProgressBar, SecondaryButton, Segmented, StatCard } from "./ui";

const modeLabels: { value: CycleMode; label: string }[] = [
  { value: "week", label: "本周" },
  { value: "month", label: "本月" },
  { value: "quarter", label: "本季度" },
];
const backLabels: Record<CycleMode, string> = { week: "本周", month: "本月", quarter: "本季" };

export function DataPage() {
  const app = useApp();
  const mode = app.cycleMode;
  const anchor = app.cycleAnchor;
  const range = cycleRange(mode, anchor);
  const current = isCurrentCycle(mode, anchor);
  const [report, setReport] = useState<string | null>(null);
  const [popoverKind, setPopoverKind] = useState<null | "total" | "done" | "overdue">(null);

  const tasks = useMemo(() => app.executionTasks.filter(t => t.start <= range.end && t.end >= range.start), [app.executionTasks, range.start, range.end]);
  const done = tasks.filter(t => t.status === "已完成");
  const overdue = tasks.filter(t => isOverdue(t.end, t.status));
  const active = tasks.filter(t => (t.status === "推进中" || t.status === "规划中") && !isOverdue(t.end, t.status));
  const planning = tasks.filter(t => t.status === "待开始" && !isOverdue(t.end, t.status));
  const rate = tasks.length ? done.length / tasks.length : 0;
  const spaces = app.data.spaces.filter(s => !s.deletedAt);

  const generateReport = () => {
    const lines = [
      `【周期汇报】${range.label}`,
      `任务总数 ${tasks.length}，已完成 ${done.length}，完成率 ${Math.round(rate * 100)}%，逾期 ${overdue.length}。`,
      "",
      "重点任务：",
      ...tasks.filter(t => t.priority === "高" && t.status !== "已完成").slice(0, 5).map(t => `· ${t.title}（${t.status}，截止 ${t.end}）`),
      overdue.length > 0 ? "" : null,
      ...(overdue.length > 0 ? ["逾期任务：", ...overdue.map(t => `· ${t.title}（截止 ${t.end}）`)] : []),
      "",
      "各空间进展：",
      ...spaces.map(space => {
        const spaceTasks = tasks.filter(t => t.spaceId === space.id);
        const spaceDone = spaceTasks.filter(t => t.status === "已完成").length;
        return `· ${space.name}：${spaceDone}/${spaceTasks.length}`;
      }),
    ].filter((line): line is string => line !== null);
    setReport(lines.join("\n"));
  };

  return (
    <div className="v2-page"><div className="v2-page-inner">
      <div className="v2-cycle-controls-row">
        <Segmented options={modeLabels} value={mode} onChange={app.setCycleMode} />
      </div>
      <div className="v2-cycle-controls-row">
        <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, -1))} aria-label="上一期"><ChevronLeft size={14} /></button>
        <button type="button" className="v2-nav-btn" onClick={() => app.setCycleAnchor(shiftCycle(mode, anchor, 1))} aria-label="下一期"><ChevronRight size={14} /></button>
        <CalendarDays size={14} className="v2-day-nav-icon" />
        <span className="v2-cycle-range">{range.label}</span>
        {!current ? <button type="button" className="v2-back-today" onClick={() => app.setCycleAnchor(todayStr())}>{backLabels[mode]}</button> : null}
      </div>

      <div className="v2-stat-grid">
        <StatCard label="任务总数" value={`${tasks.length}`} onClick={() => setPopoverKind("total")} />
        <StatCard label="已完成" value={`${done.length}`} onClick={() => setPopoverKind("done")} />
        <StatCard label="完成率" value={`${Math.round(rate * 100)}`} unit="%" trend={rate >= 0.6 ? "进展良好" : "继续加油"} trendKind={rate >= 0.6 ? "up" : "warn"} onClick={() => setPopoverKind("done")} />
        <StatCard label="逾期" value={`${overdue.length}`} trendKind={overdue.length > 0 ? "warn" : "plain"} onClick={() => setPopoverKind("overdue")} />
      </div>

      <div className="v2-panel-card v2-data-card">
        <h3 className="v2-context-heading">状态分布</h3>
        <div className="v2-stacked-bar">
          {tasks.length === 0 ? <span className="v2-stacked-empty" /> : (
            <>
              {done.length > 0 ? <span style={{ flex: done.length, background: semanticColors.success }} /> : null}
              {active.length > 0 ? <span style={{ flex: active.length, background: semanticColors.info }} /> : null}
              {planning.length > 0 ? <span style={{ flex: planning.length, background: "var(--text-tertiary)" }} /> : null}
              {overdue.length > 0 ? <span style={{ flex: overdue.length, background: semanticColors.danger }} /> : null}
            </>
          )}
        </div>
        <div className="v2-legend">
          <LegendDot color={semanticColors.success} label={`完成 ${done.length}`} />
          <LegendDot color={semanticColors.info} label={`进行 ${active.length}`} />
          <LegendDot color="var(--text-tertiary)" label={`规划 ${planning.length}`} />
          <LegendDot color={semanticColors.danger} label={`逾期 ${overdue.length}`} />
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
              <span className="v2-dot" style={{ background: spaceColor(app.spaceIndex(space.id)) }} />
              <span className="v2-data-space-name">{space.name}</span>
              <ProgressBar value={spaceRate} tint={spaceRate === 1 && spaceTasks.length > 0 ? "var(--success)" : "var(--accent)"} />
              <span className="v2-data-space-count">{spaceDone}/{spaceTasks.length}</span>
            </div>
          );
        })}
      </div>

      <div className="v2-panel-card v2-data-card">
        <div className="v2-report-head">
          <h3 className="v2-context-heading">周期汇报</h3>
          <div className="v2-report-actions">
            <SecondaryButton onClick={generateReport}>生成汇报</SecondaryButton>
            {report ? <PrimaryButton onClick={() => { void navigator.clipboard.writeText(report).then(() => app.showToast("已复制到剪贴板")); }}><ClipboardCopy size={13} /> 复制</PrimaryButton> : null}
          </div>
        </div>
        {report ? <pre className="v2-report-text">{report}</pre> : <div className="v2-panel-empty">点击「生成汇报」产出本期纯文本总结。</div>}
      </div>

      {popoverKind ? (
        <div className="v2-stat-popover-backdrop" onMouseDown={() => setPopoverKind(null)}>
          <div className="v2-stat-popover" onMouseDown={event => event.stopPropagation()}>
            <div className="v2-stat-popover-head">{popoverKind === "total" ? "全部任务" : popoverKind === "done" ? "已完成任务" : "逾期任务"}</div>
            <div className="v2-stat-popover-list">
              {(popoverKind === "total" ? tasks : popoverKind === "done" ? done : overdue).length === 0 ? (
                <div className="v2-panel-empty">无任务</div>
              ) : (popoverKind === "total" ? tasks : popoverKind === "done" ? done : overdue).map(task => (
                <button key={task.id} type="button" className="v2-stat-popover-row"
                  onClick={() => { app.navigate("task"); app.selectTask(task.id); setPopoverKind(null); }}>
                  <span className="v2-dot" style={{ background: priorityColor(task.priority) }} />
                  <span className="v2-stat-popover-title">{task.title}</span>
                  <span className="v2-stat-popover-meta">{task.status} · {task.end}</span>
                </button>
              ))}
            </div>
          </div>
        </div>
      ) : null}
    </div></div>
  );
}

function LegendDot(props: { color: string; label: string }) {
  return <span className="v2-legend-item"><span className="v2-dot" style={{ background: props.color }} />{props.label}</span>;
}
