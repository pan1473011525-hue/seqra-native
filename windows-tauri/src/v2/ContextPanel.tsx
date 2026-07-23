import { useState } from "react";
import { X, Zap, CalendarDays, User, Tag, Home, GitBranch, CalendarPlus, Clock } from "lucide-react";
import type { SpaceV2, TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { cycleRange, fullDate, isOverdue, monthDay, monthDaySlash, todayStr, weekdayNames, parseDay } from "./dates";
import { branchColor, priorityColor, spaceColor, statusColor, semanticColors } from "./theme";
import { ConfirmDialog, ProgressBar, TagChip } from "./ui";
import { TaskCheckbox } from "./TaskRow";

export function ContextPanel() {
  const app = useApp();
  const task = app.selectedTaskId ? app.data.tasks.find(t => t.id === app.selectedTaskId && !t.deletedAt) : undefined;
  return (
    <aside className="v2-context">
      {task ? <TaskDetail task={task} /> : app.route === "space" && app.selectedSpaceId && app.spaceById(app.selectedSpaceId)
        ? <SpaceDetail space={app.spaceById(app.selectedSpaceId)!} /> : <CycleOverview />}
    </aside>
  );
}

function CycleOverview() {
  const app = useApp();
  const range = cycleRange(app.cycleMode, app.cycleAnchor);
  const inCycle = app.executionTasks.filter(t => t.start <= range.end && t.end >= range.start);
  const done = inCycle.filter(t => t.status === "已完成");
  const overdue = inCycle.filter(t => isOverdue(t.end, t.status));
  const rate = inCycle.length ? done.length / inCycle.length : 0;
  const spaces = app.data.spaces.filter(s => !s.deletedAt);
  return (
    <div className="v2-context-scroll">
      <h3 className="v2-context-heading">当前周期</h3>
      <div className="v2-panel-card">
        <div className="v2-panel-range">{range.label}</div>
        <PanelRow label="任务" value={`${inCycle.length}`} />
        <PanelRow label="完成" value={`${done.length}`} valueColor="var(--success)" />
        <PanelRow label="完成率" value={`${Math.round(rate * 100)}%`} />
        <PanelRow label="逾期" value={`${overdue.length}`} valueColor={overdue.length > 0 ? "var(--danger)" : undefined} />
      </div>
      <h3 className="v2-context-heading">Space 进度</h3>
      <div className="v2-panel-card">
        {spaces.length === 0 ? <div className="v2-panel-empty">暂无空间</div> : spaces.map(space => {
          const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
          const spaceDone = tasks.filter(t => t.status === "已完成").length;
          return (
            <div key={space.id} className="v2-space-progress-row">
              <span className="v2-dot" style={{ background: spaceColor(app.spaceIndex(space.id)) }} />
              <span className="v2-space-progress-name">{space.name}</span>
              <span className="v2-space-progress-count">{spaceDone}/{tasks.length}</span>
              <ProgressBar value={tasks.length ? spaceDone / tasks.length : 0} />
            </div>
          );
        })}
      </div>
    </div>
  );
}

function PanelRow(props: { label: string; value: string; valueColor?: string }) {
  return (
    <div className="v2-panel-row">
      <span className="v2-panel-row-label">{props.label}</span>
      <span className="v2-panel-row-value" style={props.valueColor ? { color: props.valueColor } : undefined}>{props.value}</span>
    </div>
  );
}

function TaskDetail(props: { task: TaskV2 }) {
  const app = useApp();
  const task = props.task;
  const steps = app.stepsOf(task.id);
  const stepsDone = steps.filter(s => s.status === "已完成").length;
  const space = app.spaceById(task.spaceId);
  const branch = app.branchById(task.spaceModuleId);
  const focused = app.isFocus(task.id);
  const [stepDraft, setStepDraft] = useState("");
  const [confirm, setConfirm] = useState<null | { kind: "task"; task: TaskV2 } | { kind: "step"; task: TaskV2 }>(null);
  const overdue = isOverdue(task.end, task.status);
  const startDay = parseDay(task.start); const endDay = parseDay(task.end);
  const dateText = task.start === task.end
    ? `${monthDay(task.start)} ${weekdayNames[startDay.getDay()]}`
    : `${monthDay(task.start)} – ${monthDay(task.end)}`;

  const submitStep = () => { const t = stepDraft.trim(); if (t) { void app.addStep(task, t); setStepDraft(""); } };

  return (
    <div className="v2-context-scroll">
      <div className="v2-context-toprow">
        <h3 className="v2-context-heading">任务详情</h3>
        <button type="button" className={`v2-icon-btn v2-focus-btn${focused ? " on" : ""}`} title={focused ? "取消今日重点" : "设为今日重点"} onClick={() => app.toggleFocus(task.id)}><Zap size={15} /></button>
        <button type="button" className="v2-icon-btn" title="清除选中" onClick={() => app.selectTask(null)}><X size={15} /></button>
      </div>

      <div className="v2-panel-card">
        {space ? <TagChip label={space.name} color={spaceColor(app.spaceIndex(space.id))} /> : null}
        <div className={`v2-detail-title${task.status === "已完成" ? " done" : ""}`}>{task.title}</div>
        {steps.length > 0 ? (
          <div className="v2-detail-progress">
            <ProgressBar value={stepsDone / steps.length} height={4} />
            <span className="v2-detail-progress-text">{stepsDone}/{steps.length} · {Math.round((stepsDone / steps.length) * 100)}%</span>
          </div>
        ) : (
          <div className="v2-detail-status"><span className="v2-dot" style={{ background: statusColor(task.status) }} /><span style={{ color: statusColor(task.status) }}>{task.status}</span></div>
        )}
      </div>

      <div className="v2-panel-card">
        <MetaRow icon={<CalendarDays size={13} />} label="日期" value={dateText} valueColor={overdue ? "var(--danger)" : undefined} />
        {task.owner ? <MetaRow icon={<User size={13} />} label="负责人" value={task.owner} /> : null}
        <MetaRow icon={<Tag size={13} />} label="优先级" value={task.priority} valueColor={priorityColor(task.priority)} />
        {space ? <MetaRow icon={<Home size={13} />} label="空间" value={space.name} /> : null}
        {branch ? <MetaRow icon={<GitBranch size={13} />} label="分支" value={branch.name} /> : null}
        {!space ? <MetaRow icon={<Home size={13} />} label="归属" value="暂不分类" muted /> : null}
      </div>

      {task.note ? <div className="v2-panel-card"><div className="v2-detail-note">{task.note}</div></div> : null}

      <div className="v2-panel-card">
        <div className="v2-detail-steps-head">
          <h4>子任务 {stepsDone}/{steps.length}</h4>
        </div>
        {steps.length > 0 ? <ProgressBar value={steps.length ? stepsDone / steps.length : 0} height={4} /> : null}
        <div className="v2-detail-steps">
          {steps.map(step => (
            <div key={step.id} className="v2-step-row"
              onContextMenu={event => { event.preventDefault(); setConfirm({ kind: "step", task: step }); }}>
              <TaskCheckbox task={step} onToggle={() => void app.toggleStepDone(step)} />
              <span className={`v2-step-title${step.status === "已完成" ? " done" : ""}`}>{step.title}</span>
              <span className="v2-step-date">{step.status === "已完成" ? "已完成" : monthDaySlash(step.end)}</span>
            </div>
          ))}
        </div>
        <div className="v2-step-add">
          <input value={stepDraft} placeholder="＋ 添加子任务" onChange={event => setStepDraft(event.target.value)}
            onKeyDown={event => { if (event.key === "Enter") submitStep(); }} />
        </div>
      </div>

      <div className="v2-detail-actions">
        <button type="button" className="v2-btn v2-btn-primary" style={{ height: 32 }} onClick={() => window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: task.id }))}>编辑任务</button>
        <button type="button" className="v2-btn v2-btn-danger-outline" style={{ height: 32 }} onClick={() => setConfirm({ kind: "task", task })}>移到回收站</button>
      </div>
      {confirm ? <ConfirmDialog title={confirm.kind === "step" ? "删除子任务" : "移到回收站"} message={confirm.kind === "step" ? `「${confirm.task.title}」将被删除。` : `「${confirm.task.title}」将保留 15 天，随后自动彻底删除。`} confirmLabel={confirm.kind === "step" ? "删除" : "移入回收站"} danger onConfirm={() => { if (confirm.kind === "step") void app.deleteStep(confirm.task); else void app.softDeleteTask(confirm.task); setConfirm(null); }} onCancel={() => setConfirm(null)} /> : null}
    </div>
  );
}

function MetaRow(props: { icon: React.ReactNode; label: string; value: string; valueColor?: string; muted?: boolean }) {
  return (
    <div className="v2-meta-row">
      <span className="v2-meta-icon">{props.icon}</span>
      <span className="v2-meta-label">{props.label}</span>
      <span className={`v2-meta-value${props.muted ? " muted" : ""}`} style={props.valueColor ? { color: props.valueColor } : undefined}>{props.value}</span>
    </div>
  );
}

function SpaceDetail(props: { space: SpaceV2 }) {
  const app = useApp();
  const space = props.space;
  const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
  const done = tasks.filter(t => t.status === "已完成").length;
  const active = tasks.filter(t => t.status === "推进中" || t.status === "规划中").length;
  const pending = tasks.length - done - active;
  const rate = tasks.length ? done / tasks.length : 0;
  const branches = app.branchesOf(space.id);
  const color = spaceColor(app.spaceIndex(space.id));
  const created = space.createdAt ? fullDate(space.createdAt.slice(0, 10)) : "";
  const updated = space.updatedAt ? fullDate(space.updatedAt.slice(0, 10)) : "";

  return (
    <div className="v2-context-scroll">
      <div className="v2-space-detail-head">
        <span className="v2-space-icon" style={{ background: color }}><GitBranch size={17} color="#fff" /></span>
        <div>
          <div className="v2-space-detail-name">{space.name}</div>
          <TagChip label="项目空间" color="var(--accent-deep)" />
        </div>
      </div>
      <div className="v2-detail-note">{space.description || "暂无描述"}</div>
      {created ? <div className="v2-space-meta"><CalendarPlus size={12} /> 创建于 {created}</div> : null}
      {updated ? <div className="v2-space-meta"><Clock size={12} /> 更新于 {updated}</div> : null}
      <div className="v2-divider" />
      <div className="v2-donut-wrap">
        <Donut done={done} active={active} pending={pending} total={tasks.length} />
        <div className="v2-donut-legend">
          <LegendRow color={semanticColors.success} label="已完成" count={done} />
          <LegendRow color={semanticColors.info} label="进行中" count={active} />
          <LegendRow color={semanticColors.warning} label="待处理" count={pending} />
        </div>
      </div>
      <h3 className="v2-context-heading">标签分布</h3>
      <div className="v2-branch-chips">
        {branches.map((branch, index) => {
          const count = tasks.filter(t => t.spaceModuleId === branch.id).length;
          return <TagChip key={branch.id} label={`${branch.name} ${count}`} color={branchColor(index)} />;
        })}
        {tasks.some(t => !t.spaceModuleId) ? <TagChip label={`未分配分支 ${tasks.filter(t => !t.spaceModuleId).length}`} /> : null}
      </div>
      <h3 className="v2-context-heading">整体进度</h3>
      <div className="v2-panel-card">
        <div className="v2-panel-row"><span className="v2-panel-row-label">{Math.round(rate * 100)}%</span></div>
        <ProgressBar value={rate} tint="var(--success)" />
      </div>
    </div>
  );
}

function LegendRow(props: { color: string; label: string; count: number }) {
  return <div className="v2-legend-row"><span className="v2-dot" style={{ background: props.color }} />{props.label}<span className="v2-legend-count">{props.count}</span></div>;
}

function Donut(props: { done: number; active: number; pending: number; total: number }) {
  const size = 88; const stroke = 10; const r = (size - stroke) / 2; const c = 2 * Math.PI * r;
  const segments = [
    { value: props.done, color: semanticColors.success },
    { value: props.active, color: semanticColors.info },
    { value: props.pending, color: semanticColors.warning },
  ].filter(s => s.value > 0);
  let offset = 0;
  return (
    <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`} className="v2-donut">
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="var(--progress-track)" strokeWidth={stroke} />
      {props.total > 0 ? segments.map((seg, i) => {
        const len = (seg.value / props.total) * c;
        const el = <circle key={i} cx={size / 2} cy={size / 2} r={r} fill="none" stroke={seg.color} strokeWidth={stroke}
          strokeDasharray={`${len} ${c - len}`} strokeDashoffset={-offset} transform={`rotate(-90 ${size / 2} ${size / 2})`} />;
        offset += len;
        return el;
      }) : null}
      <text x="50%" y="48%" textAnchor="middle" dominantBaseline="middle" className="v2-donut-total">{props.total}</text>
      <text x="50%" y="64%" textAnchor="middle" dominantBaseline="middle" className="v2-donut-label">总任务</text>
    </svg>
  );
}
