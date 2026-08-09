import { useEffect, useRef, useState } from "react";
import type { CSSProperties, DragEvent } from "react";
import { X, Zap, CalendarDays, User, Tag, Home, GitBranch, CalendarPlus, Clock, Folder, Copy } from "lucide-react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";
import type { SpaceV2, TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { cycleRange, fullDate, isOverdue, monthDay, monthDaySlash, weekdayNames, parseDay } from "./dates";
import { branchColor, noteColors, priorityColor, spaceColor, statusColor, semanticColors } from "./theme";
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

// 未选中任务/Space 时的行动面板（macOS ContextPanelView.swift actionOverview）：
// 待处理前3 / 本期动态前3 / Space 概览前3，右栏不再重复数据页统计。
function CycleOverview() {
  const app = useApp();
  const range = cycleRange(app.cycleMode, app.cycleAnchor);
  const pending = app.executionTasks
    .filter(t => t.status !== "已完成")
    .sort((a, b) => {
      const ao = isOverdue(a.end, a.status) ? 1 : 0;
      const bo = isOverdue(b.end, b.status) ? 1 : 0;
      if (ao !== bo) return bo - ao;
      return a.end.localeCompare(b.end);
    })
    .slice(0, 3);
  const recent = app.executionTasks
    .filter(t => (t.updatedAt ?? "").slice(0, 10) >= range.start && (t.updatedAt ?? "").slice(0, 10) <= range.end)
    .sort((a, b) => (b.updatedAt ?? "").localeCompare(a.updatedAt ?? ""))
    .slice(0, 3);
  const spaces = app.data.spaces.filter(s => !s.deletedAt).slice(0, 3);
  return (
    <div className="v2-context-scroll">
      <h3 className="v2-context-heading">待处理</h3>
      {pending.length === 0 ? (
        <div className="v2-panel-card"><div className="v2-panel-empty">当前没有需要立即处理的任务</div></div>
      ) : (
        <div className="v2-panel-card" style={{ gap: 2, paddingTop: 6, paddingBottom: 6 }}>
          {pending.map(task => <ActionTaskRow key={task.id} task={task} showsUpdate={false} />)}
        </div>
      )}

      <h3 className="v2-context-heading">本期动态</h3>
      {recent.length === 0 ? (
        <div className="v2-panel-card"><div className="v2-panel-empty">{range.label}内还没有记录到任务更新</div></div>
      ) : (
        <div className="v2-panel-card" style={{ gap: 2, paddingTop: 6, paddingBottom: 6 }}>
          {recent.map(task => <ActionTaskRow key={task.id} task={task} showsUpdate />)}
        </div>
      )}

      <h3 className="v2-context-heading">Space 概览</h3>
      <div className="v2-panel-card" style={{ gap: 9 }}>
        {spaces.length === 0 ? <div className="v2-panel-empty">暂无空间</div> : spaces.map(space => {
          const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
          const done = tasks.filter(t => t.status === "已完成").length;
          return (
            <div key={space.id} style={{ display: "flex", alignItems: "center", gap: 7 }}>
              <span className="v2-dot" style={{ background: spaceColor(app.spaceIndex(space.id)) }} />
              <span style={{ flex: 1, minWidth: 0, fontSize: 11, fontWeight: 500, color: "var(--text-primary)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{space.name}</span>
              <span style={{ fontSize: 10, color: "var(--text-tertiary)", fontVariantNumeric: "tabular-nums" }}>{done}/{tasks.length}</span>
            </div>
          );
        })}
      </div>
    </div>
  );
}

function ActionTaskRow(props: { task: TaskV2; showsUpdate: boolean }) {
  const app = useApp();
  const task = props.task;
  const strong = noteColors[task.noteColor]?.strong ?? "#8FA1B5";
  const [hovered, setHovered] = useState(false);
  return (
    <button
      type="button"
      onClick={() => app.selectTask(task.id)}
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      style={{
        display: "flex", alignItems: "center", gap: 6, width: "100%", textAlign: "left",
        padding: "6px 7px", border: "none", borderRadius: 6, cursor: "pointer", font: "inherit",
        background: hovered ? "var(--control-fill)" : "transparent", color: "var(--text-primary)",
      }}
    >
      <span className="v2-dot" style={{ background: strong }} />
      <span style={{ flex: 1, minWidth: 0 }}>
        <span style={{ display: "block", fontSize: 11, fontWeight: 500, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{task.title}</span>
        <span style={{ display: "block", fontSize: 10, color: "var(--text-tertiary)" }}>{props.showsUpdate ? `本期已更新 · ${task.status}` : `截止 ${monthDaySlash(task.end)} · ${task.status}`}</span>
      </span>
    </button>
  );
}

function TaskDetail(props: { task: TaskV2 }) {
  const app = useApp();
  // appRef 始终指向最新一次 render 的 store，供异步重排中逐条读取最新状态。
  const appRef = useRef(app);
  appRef.current = app;
  const task = props.task;
  const steps = app.stepsOf(task.id);
  const stepsDone = steps.filter(s => s.status === "已完成").length;
  const space = app.spaceById(task.spaceId);
  const branch = app.branchById(task.spaceModuleId);
  const focused = app.isFocus(task.id);
  const [stepDraft, setStepDraft] = useState("");
  const [confirm, setConfirm] = useState<null | { kind: "task"; task: TaskV2 } | { kind: "step"; task: TaskV2 }>(null);
  const [dragId, setDragId] = useState<string | null>(null);
  const [dropTarget, setDropTarget] = useState<{ stepId: string; placement: "before" | "after" } | null>(null);
  const overdue = isOverdue(task.end, task.status);
  const startDay = parseDay(task.start); const endDay = parseDay(task.end);
  const dateText = task.start === task.end
    ? `${monthDay(task.start)} ${weekdayNames[startDay.getDay()]}`
    : `${monthDay(task.start)} – ${monthDay(task.end)}`;

  const submitStep = () => { const t = stepDraft.trim(); if (t) { void app.addStep(task, t); setStepDraft(""); } };

  // 子任务拖拽重排（macOS ContextPanelView.swift StepReorderDropDelegate / reorderSteps）：
  // 仅在同一父任务的子任务间重排，新顺序按 (index+1)*10 重新编号 stepOrder，并对每个
  // 顺序变化的子任务调用 updateTask。store 的 updateTask 基于最新 data 提交，故逐条串行
  // 提交并在每条之间等待 React 提交最新状态，避免多次提交互相覆盖。
  const reorderSteps = async (draggedId: string, targetId: string, after: boolean) => {
    if (draggedId === targetId) return;
    const current = appRef.current.stepsOf(task.id);
    const orderedIds = current.map(s => s.id);
    const fromIndex = orderedIds.indexOf(draggedId);
    if (fromIndex < 0) return;
    orderedIds.splice(fromIndex, 1);
    const targetIndex = orderedIds.indexOf(targetId);
    if (targetIndex < 0) return;
    orderedIds.splice(targetIndex + (after ? 1 : 0), 0, draggedId);
    const byId = new Map<string, TaskV2>(current.map(s => [s.id, s]));
    const updatedSteps = orderedIds
      .map((id, index) => {
        const step = byId.get(id);
        if (!step) return null;
        const stepOrder = (index + 1) * 10;
        return step.stepOrder === stepOrder ? null : { ...step, stepOrder };
      })
      .filter((step): step is TaskV2 => !!step);
    for (const step of updatedSteps) {
      await appRef.current.updateTask(step);
      for (let i = 0; i < 30; i++) {
        const applied = appRef.current.data.tasks.find(t => t.id === step.id)?.stepOrder;
        if (applied === step.stepOrder) break;
        await new Promise(resolve => setTimeout(resolve, 0));
      }
    }
    setDragId(null);
    setDropTarget(null);
  };

  const handleStepDragOver = (event: DragEvent<HTMLDivElement>, step: TaskV2) => {
    if (dragId === step.id) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = "move";
    const rect = event.currentTarget.getBoundingClientRect();
    const placement: "before" | "after" = event.clientY < rect.top + rect.height / 2 ? "before" : "after";
    setDropTarget(prev => prev && prev.stepId === step.id && prev.placement === placement ? prev : { stepId: step.id, placement });
  };

  const handleStepDrop = (event: DragEvent<HTMLDivElement>, step: TaskV2) => {
    event.preventDefault();
    const draggedId = dragId ?? event.dataTransfer.getData("text/plain");
    const rect = event.currentTarget.getBoundingClientRect();
    const placement: "before" | "after" = dropTarget?.stepId === step.id
      ? dropTarget.placement
      : event.clientY < rect.top + rect.height / 2 ? "before" : "after";
    setDragId(null);
    setDropTarget(null);
    if (draggedId && draggedId !== step.id) void reorderSteps(draggedId, step.id, placement === "after");
  };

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

      <WorkFolderLink taskId={task.id} />

      {task.note ? <div className="v2-panel-card"><div className="v2-detail-note">{task.note}</div></div> : null}

      <div className="v2-panel-card">
        <div className="v2-detail-steps-head">
          <h4>子任务 {stepsDone}/{steps.length}</h4>
        </div>
        {steps.length > 0 ? <ProgressBar value={steps.length ? stepsDone / steps.length : 0} height={4} /> : null}
        <div className="v2-detail-steps">
          {steps.map(step => {
            const isDragging = dragId === step.id;
            const isDropBefore = dropTarget?.stepId === step.id && dropTarget.placement === "before";
            const isDropAfter = dropTarget?.stepId === step.id && dropTarget.placement === "after";
            return (
              <div key={step.id} className="v2-step-row"
                draggable
                onDragStart={event => { event.dataTransfer.setData("text/plain", step.id); event.dataTransfer.effectAllowed = "move"; setDragId(step.id); }}
                onDragEnd={() => { setDragId(null); setDropTarget(null); }}
                onDragOver={event => handleStepDragOver(event, step)}
                onDragLeave={() => setDropTarget(prev => prev?.stepId === step.id ? null : prev)}
                onDrop={event => handleStepDrop(event, step)}
                onContextMenu={event => { event.preventDefault(); setConfirm({ kind: "step", task: step }); }}
                style={{ position: "relative", background: isDragging ? "var(--accent-soft)" : undefined, opacity: isDragging ? 0.72 : 1, cursor: "grab" }}
              >
                {isDropBefore ? <span style={{ position: "absolute", left: 4, right: 4, top: 0, height: 2, borderRadius: 1, background: "var(--accent)", pointerEvents: "none" }} /> : null}
                {isDropAfter ? <span style={{ position: "absolute", left: 4, right: 4, bottom: 0, height: 2, borderRadius: 1, background: "var(--accent)", pointerEvents: "none" }} /> : null}
                <TaskCheckbox task={step} onToggle={() => void app.toggleStepDone(step)} />
                <span className={`v2-step-title${step.status === "已完成" ? " done" : ""}`}>{step.title}</span>
                <span className="v2-step-date">{step.status === "已完成" ? "已完成" : monthDaySlash(step.end)}</span>
              </div>
            );
          })}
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

// 工作文件夹（macOS ContextPanelView.swift TaskFolderButton）：链接只保存在本机，
// 不进入任务同步数据。Windows 端未启用 opener 插件，故用「复制路径」代替直接打开，
// 用户可粘贴到资源管理器地址栏打开。
function WorkFolderLink(props: { taskId: string }) {
  const app = useApp();
  const [folder, setFolder] = useState<string | null>(null);
  useEffect(() => {
    let cancelled = false;
    invoke<string | null>("get_task_folder_link", { taskId: props.taskId })
      .then(path => { if (!cancelled) setFolder(path); })
      .catch(() => { if (!cancelled) setFolder(null); });
    return () => { cancelled = true; };
  }, [props.taskId]);

  const chooseFolder = async () => {
    try {
      const selected = await open({ directory: true, title: "选择任务工作文件夹" });
      if (!selected) return;
      await invoke("set_task_folder_link", { taskId: props.taskId, folderPath: selected });
      setFolder(selected);
      app.showToast("已关联工作文件夹");
    } catch (err) {
      app.showToast(`选择文件夹失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  };

  const removeLink = async () => {
    try {
      await invoke("remove_task_folder_link", { taskId: props.taskId });
      setFolder(null);
      app.showToast("已移除工作文件夹链接");
    } catch (err) {
      app.showToast(`移除链接失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  };

  const copyPath = async () => {
    if (!folder) return;
    try {
      await navigator.clipboard.writeText(folder);
      app.showToast("已复制文件夹路径");
    } catch {
      app.showToast("复制失败，请手动复制路径", "error");
    }
  };

  const btnStyle: CSSProperties = { fontSize: 11, padding: "4px 8px", borderRadius: 6, border: "1px solid var(--field-stroke)", background: "var(--field-background)", color: "var(--text-secondary)", cursor: "pointer", lineHeight: 1.5 };
  const btnStrong: CSSProperties = { ...btnStyle, color: "var(--accent)", borderColor: "color-mix(in srgb, var(--accent) 40%, transparent)", background: "var(--accent-soft)" };
  const btnDanger: CSSProperties = { ...btnStyle, color: "var(--danger)", borderColor: "color-mix(in srgb, var(--danger) 45%, transparent)" };

  return (
    <div className="v2-panel-card">
      <div className="v2-meta-row">
        <span className="v2-meta-icon"><Folder size={13} /></span>
        <span className="v2-meta-label">工作文件夹</span>
        <span style={{ marginLeft: "auto", fontSize: 10, color: "var(--text-tertiary)" }}>{folder ? "已关联" : "未关联"}</span>
      </div>
      {folder ? (
        <>
          <div style={{ fontSize: 10, color: "var(--text-secondary)", wordBreak: "break-all", lineHeight: 1.6 }} title={folder}>{folder}</div>
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            <button type="button" style={btnStrong} onClick={copyPath}><Copy size={11} style={{ verticalAlign: -1, marginRight: 3 }} />复制路径</button>
            <button type="button" style={btnStyle} onClick={chooseFolder}>重新链接</button>
            <button type="button" style={btnDanger} onClick={removeLink}>移除</button>
          </div>
        </>
      ) : (
        <button type="button" style={btnStrong} onClick={chooseFolder}>选择文件夹</button>
      )}
      <div style={{ fontSize: 10, color: "var(--text-tertiary)", lineHeight: 1.5 }}>工作文件夹只保存在本机，不会同步到其他设备；复制路径后可在资源管理器中打开。</div>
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
