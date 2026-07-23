import { useMemo, useRef, useState, useLayoutEffect } from "react";
import { GitBranch, LayoutGrid, MoreHorizontal, Plus, Star } from "lucide-react";
import type { SpaceModuleV2, SpaceV2, TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { monthDay, parseDay, todayStr } from "./dates";
import { branchColor, connectorColor, priorityColor, spaceColor, statusColor } from "./theme";
import { ContextMenu, EmptyState, PrimaryButton, ProgressBar, Segmented, TagChip, type MenuItem } from "./ui";
import { TaskRow } from "./TaskRow";
import { SpaceCreateSheet, SpaceEditSheet, BranchAddTaskSheet } from "./SpaceSheets";
import { ConfirmDialog, PromptDialog } from "./ui";

type Dialog =
  | { kind: "createSpace" }
  | { kind: "editSpace"; spaceId: string }
  | { kind: "renameSpace"; space: SpaceV2 }
  | { kind: "deleteSpace"; space: SpaceV2 }
  | { kind: "newBranch"; spaceId: string }
  | { kind: "renameBranch"; branch: SpaceModuleV2 }
  | { kind: "deleteBranch"; branch: SpaceModuleV2 }
  | { kind: "branchAddTask"; spaceId: string; branchId: string }
  | { kind: "deleteTask"; task: TaskV2 };

export function SpacePage(props: { onNewTask: (spaceId?: string | null, branchId?: string | null) => void }) {
  const app = useApp();
  const [dialog, setDialog] = useState<Dialog | null>(null);
  const space = app.selectedSpaceId ? app.spaceById(app.selectedSpaceId) : undefined;

  return (
    <div className="v2-page v2-space-page">
      {!space ? <SpaceOverview onDialog={setDialog} /> : <SpaceDetailView space={space} onDialog={setDialog} onNewTask={props.onNewTask} />}
      {dialog?.kind === "createSpace" ? <SpaceCreateSheet onClose={() => setDialog(null)} onCreated={id => app.selectSpace(id)} /> : null}
      {dialog?.kind === "editSpace" ? <SpaceEditSheet spaceId={dialog.spaceId} onClose={() => setDialog(null)} /> : null}
      {dialog?.kind === "renameSpace" ? <PromptDialog title="重命名空间" initialValue={dialog.space.name} confirmLabel="保存"
        onConfirm={value => { void app.renameSpace(dialog.space, value); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
      {dialog?.kind === "deleteSpace" ? <ConfirmDialog title="删除空间" message={`「${dialog.space.name}」将被删除，空间内任务将转为暂不分类。`} confirmLabel="删除空间" danger
        onConfirm={() => { void app.deleteSpace(dialog.space); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
      {dialog?.kind === "newBranch" ? <PromptDialog title="新建分支" placeholder="分支名称" confirmLabel="创建"
        onConfirm={value => { void app.createBranch(dialog.spaceId, value); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
      {dialog?.kind === "renameBranch" ? <PromptDialog title="重命名分支" initialValue={dialog.branch.name} confirmLabel="保存"
        onConfirm={value => { void app.renameBranch(dialog.branch, value); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
      {dialog?.kind === "deleteBranch" ? <ConfirmDialog title="删除分支" message={`「${dialog.branch.name}」将被删除，任务将保留在空间中，并移入「未分配分支」。`} confirmLabel="删除分支" danger
        onConfirm={() => { void app.deleteBranch(dialog.branch); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
      {dialog?.kind === "branchAddTask" ? <BranchAddTaskSheet spaceId={dialog.spaceId} branchId={dialog.branchId}
        onClose={() => setDialog(null)} onCreateNew={() => { setDialog(null); props.onNewTask(dialog.spaceId, dialog.branchId); }} /> : null}
      {dialog?.kind === "deleteTask" ? <ConfirmDialog title="移到回收站" message={`「${dialog.task.title}」将移入回收站，15 天后自动彻底删除。`} confirmLabel="移到回收站" danger
        onConfirm={() => { void app.softDeleteTask(dialog.task); setDialog(null); }} onCancel={() => setDialog(null)} /> : null}
    </div>
  );
}

function SpaceOverview(props: { onDialog: (d: Dialog) => void }) {
  const app = useApp();
  const spaces = app.data.spaces.filter(s => !s.deletedAt);
  return (
    <div className="v2-page-inner">
      <div className="v2-space-overview-head">
        <h1 className="v2-page-title">空间</h1>
        <PrimaryButton onClick={() => props.onDialog({ kind: "createSpace" })}>＋ 新建空间</PrimaryButton>
      </div>
      {spaces.length === 0 ? (
        <EmptyState icon={<LayoutGrid size={28} />} title="还没有任何空间" detail="创建第一个项目空间，用画布组织分支与任务。"
          action={<PrimaryButton onClick={() => props.onDialog({ kind: "createSpace" })}>＋ 新建空间</PrimaryButton>} />
      ) : (
        <div className="v2-space-grid">
          {spaces.map(space => {
            const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
            const done = tasks.filter(t => t.status === "已完成").length;
            const rate = tasks.length ? done / tasks.length : 0;
            return (
              <button key={space.id} type="button" className="v2-space-card" onClick={() => app.selectSpace(space.id)}>
                <div className="v2-space-card-head">
                  <span className="v2-space-icon" style={{ background: spaceColor(app.spaceIndex(space.id)) }}><GitBranch size={17} color="#fff" /></span>
                  <div className="v2-space-card-title">
                    <div className="v2-space-card-name">{space.name}</div>
                    <div className="v2-space-card-desc">{space.description || "项目空间"}</div>
                  </div>
                </div>
                <ProgressBar value={rate} />
                <div className="v2-space-card-foot">
                  <span>{tasks.length - done} 进行中 / {done} 已完成</span>
                  <span className="v2-space-card-pct">{Math.round(rate * 100)}%</span>
                </div>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

function SpaceDetailView(props: { space: SpaceV2; onDialog: (d: Dialog) => void; onNewTask: (spaceId?: string | null, branchId?: string | null) => void }) {
  const app = useApp();
  const { space } = props;
  const [menu, setMenu] = useState<{ x: number; y: number; items: MenuItem[] } | null>(null);

  const spaceMenu: MenuItem[] = [
    { label: "重命名空间", onSelect: () => props.onDialog({ kind: "renameSpace", space }) },
    { label: "编辑空间", onSelect: () => props.onDialog({ kind: "editSpace", spaceId: space.id }) },
    { label: "删除空间", danger: true, onSelect: () => props.onDialog({ kind: "deleteSpace", space }) },
  ];

  return (
    <div className="v2-space-detail">
      <header className="v2-space-header">
        <div className="v2-breadcrumb">
          <button type="button" className="v2-breadcrumb-back" onClick={() => app.selectSpace(null)}>空间</button>
          <span className="v2-breadcrumb-sep">›</span>
          <span className="v2-breadcrumb-current">{space.name}</span>
          <Star size={15} className="v2-breadcrumb-star" />
        </div>
        <Segmented options={[{ value: "canvas", label: "画布视图" }, { value: "list", label: "列表视图" }]}
          value={app.spaceViewMode} onChange={app.setSpaceViewMode} />
      </header>
      {app.spaceViewMode === "canvas"
        ? <CanvasView space={space} spaceMenu={spaceMenu} onDialog={props.onDialog} onMenu={setMenu} onNewTask={props.onNewTask} />
        : <ListView space={space} spaceMenu={spaceMenu} onDialog={props.onDialog} onMenu={setMenu} />}
      {menu ? <ContextMenu x={menu.x} y={menu.y} items={menu.items} onClose={() => setMenu(null)} /> : null}
    </div>
  );
}

function CanvasView(props: { space: SpaceV2; spaceMenu: MenuItem[]; onDialog: (d: Dialog) => void; onMenu: (m: { x: number; y: number; items: MenuItem[] } | null) => void; onNewTask: (spaceId?: string | null, branchId?: string | null) => void }) {
  const app = useApp();
  const { space } = props;
  const branches = app.branchesOf(space.id);
  const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
  const unassigned = tasks.filter(t => !t.spaceModuleId);
  const done = tasks.filter(t => t.status === "已完成").length;
  const active = tasks.filter(t => t.status === "推进中").length;
  const pendingCount = tasks.length - done - active;
  const rate = tasks.length ? done / tasks.length : 0;
  const rootRef = useRef<HTMLDivElement>(null);
  const connectorsRef = useRef<HTMLDivElement>(null);
  const columnRefs = useRef<(HTMLDivElement | null)[]>([]);
  const [paths, setPaths] = useState<string[]>([]);

  const columnCount = branches.length + (unassigned.length > 0 ? 1 : 0);

  useLayoutEffect(() => {
    const compute = () => {
      const root = rootRef.current;
      const connectors = connectorsRef.current;
      if (!root || !connectors) return;
      const connRect = connectors.getBoundingClientRect();
      const rootRect = root.getBoundingClientRect();
      const startX = rootRect.left - connRect.left + rootRect.width / 2;
      const next: string[] = [];
      for (let i = 0; i < columnCount; i++) {
        const col = columnRefs.current[i];
        if (!col) continue;
        const rect = col.getBoundingClientRect();
        const endX = rect.left - connRect.left + rect.width / 2;
        const endY = rect.top - connRect.top;
        const midY = endY / 2;
        next.push(`M ${startX} 0 C ${startX} ${midY}, ${endX} ${midY}, ${endX} ${endY}`);
      }
      setPaths(next);
    };
    compute();
    window.addEventListener("resize", compute);
    return () => window.removeEventListener("resize", compute);
  }, [columnCount, branches.length, tasks.length, unassigned.length]);

  const columns: ({ branch: SpaceModuleV2 | null; tasks: TaskV2[] })[] = [
    ...branches.map(branch => ({ branch, tasks: tasks.filter(t => t.spaceModuleId === branch.id) })),
    ...(unassigned.length > 0 ? [{ branch: null, tasks: unassigned }] : []),
  ];

  return (
    <div className="v2-canvas-scroll">
      <div className="v2-canvas">
        <div className="v2-canvas-root-wrap">
          <div ref={rootRef} className="v2-canvas-root" onClick={() => app.selectTask(null)}>
            <div className="v2-canvas-root-top">
              <span className="v2-space-icon" style={{ background: spaceColor(app.spaceIndex(space.id)) }}><GitBranch size={17} color="#fff" /></span>
              <span className="v2-canvas-root-name">{space.name}</span>
              <TagChip label="项目空间" color="var(--accent-deep)" />
              <button type="button" className="v2-icon-btn v2-canvas-menu-btn" onClick={event => { event.stopPropagation(); props.onMenu({ x: event.clientX, y: event.clientY, items: props.spaceMenu }); }}><MoreHorizontal size={15} /></button>
            </div>
            {space.description ? <div className="v2-canvas-root-desc">{space.description}</div> : null}
            <ProgressBar value={rate} />
            <div className="v2-canvas-root-stats">整体进度 {Math.round(rate * 100)}%</div>
            <div className="v2-canvas-root-counts">🕐 {active} 进行中 · ✅ {done} 已完成 · ⏳ {pendingCount} 待处理</div>
          </div>
        </div>
        <div className="v2-canvas-connectors" ref={connectorsRef}>
          <svg className="v2-canvas-svg">
            {paths.map((d, i) => <path key={i} d={d} fill="none" stroke={connectorColor} strokeWidth={1.5} />)}
            {paths.map((_, i) => {
              const col = columnRefs.current[i];
              if (!col || !connectorsRef.current) return null;
              const rect = col.getBoundingClientRect();
              const connRect = connectorsRef.current.getBoundingClientRect();
              return <circle key={`dot-${i}`} cx={rect.left - connRect.left + rect.width / 2} cy={rect.top - connRect.top} r={3} fill={connectorColor} />;
            })}
          </svg>
        </div>
        <div className="v2-canvas-columns">
          {columns.map((column, index) => (
            <BranchColumn key={column.branch?.id ?? "__unassigned"} refEl={el => { columnRefs.current[index] = el; }}
              column={column} index={index} space={space} onDialog={props.onDialog} onMenu={props.onMenu} onNewTask={props.onNewTask} />
          ))}
          <button type="button" className="v2-add-branch" onClick={() => props.onDialog({ kind: "newBranch", spaceId: space.id })}>
            <Plus size={15} /> 添加分支
          </button>
        </div>
      </div>
    </div>
  );
}

function BranchColumn(props: {
  refEl: (el: HTMLDivElement | null) => void;
  column: { branch: SpaceModuleV2 | null; tasks: TaskV2[] };
  index: number; space: SpaceV2;
  onDialog: (d: Dialog) => void;
  onMenu: (m: { x: number; y: number; items: MenuItem[] } | null) => void;
  onNewTask: (spaceId?: string | null, branchId?: string | null) => void;
}) {
  const app = useApp();
  const { column, index, space } = props;
  const color = column.branch ? branchColor(index) : "var(--text-tertiary)";
  const doneCount = column.tasks.filter(t => t.status === "已完成").length;
  const branchMenu: MenuItem[] = column.branch ? [
    { label: "重命名分支", onSelect: () => props.onDialog({ kind: "renameBranch", branch: column.branch! }) },
    { label: "删除分支", danger: true, onSelect: () => props.onDialog({ kind: "deleteBranch", branch: column.branch! }) },
  ] : [];

  return (
    <div className="v2-branch-column" style={{ background: `color-mix(in srgb, ${color} 6%, transparent)` }}>
      <div ref={props.refEl} className="v2-branch-head">
        <div className="v2-branch-head-bar" style={{ background: color }} />
        <div className="v2-branch-head-row">
          <span className="v2-branch-index" style={{ color }}>{column.branch ? String(index + 1).padStart(2, "0") : "未"}</span>
          <span className="v2-branch-name">{column.branch?.name ?? "未分配分支"}</span>
          {column.branch ? (
            <button type="button" className="v2-icon-btn v2-canvas-menu-btn" onClick={event => props.onMenu({ x: event.clientX, y: event.clientY, items: branchMenu })}><MoreHorizontal size={14} /></button>
          ) : null}
        </div>
        <div className="v2-branch-count">{doneCount}/{column.tasks.length} 完成</div>
      </div>
      <div className="v2-branch-tasks">
        {column.tasks.map(task => <MiniTaskCard key={task.id} task={task} />)}
      </div>
      {column.branch ? (
        <button type="button" className="v2-add-task" onClick={() => props.onDialog({ kind: "branchAddTask", spaceId: space.id, branchId: column.branch!.id })}>＋ 添加任务</button>
      ) : null}
    </div>
  );
}

function MiniTaskCard(props: { task: TaskV2 }) {
  const app = useApp();
  const task = props.task;
  const done = task.status === "已完成";
  const isToday = task.end === todayStr();
  return (
    <div
      className={`v2-mini-card${app.selectedTaskId === task.id ? " selected" : ""}`}
      onClick={() => app.selectTask(task.id)}
      onContextMenu={event => { event.preventDefault(); event.stopPropagation(); }}
    >
      <div className="v2-mini-card-top">
        <span className={`v2-mini-card-title${done ? " done" : ""}`}>{task.title}</span>
        <TagChip label={task.priority} color={priorityColor(task.priority)} />
      </div>
      <div className="v2-mini-card-bottom">
        <span style={{ color: statusColor(task.status) }}>{task.status}</span>
        <span className="v2-mini-card-date">{isToday ? "今天" : monthDay(task.end)}</span>
      </div>
    </div>
  );
}

function ListView(props: { space: SpaceV2; spaceMenu: MenuItem[]; onDialog: (d: Dialog) => void; onMenu: (m: { x: number; y: number; items: MenuItem[] } | null) => void }) {
  const app = useApp();
  const { space } = props;
  const branches = app.branchesOf(space.id);
  const tasks = app.executionTasks.filter(t => t.spaceId === space.id);
  const done = tasks.filter(t => t.status === "已完成").length;
  const unassigned = tasks.filter(t => !t.spaceModuleId);
  const uncategorized = app.executionTasks.filter(t => !t.spaceId);
  const isToday = (day: string) => day === todayStr();
  const dateText = (task: TaskV2) => isToday(task.end) ? "今天" : monthDay(task.end);

  return (
    <div className="v2-space-list-scroll">
      <div className="v2-space-list-card">
        <div className="v2-space-list-head">
          <span className="v2-space-icon" style={{ background: spaceColor(app.spaceIndex(space.id)), width: 28, height: 28 }}><GitBranch size={14} color="#fff" /></span>
          <span className="v2-space-list-name">{space.name}</span>
          <TagChip label="项目空间" color="var(--accent-deep)" />
          <span className="v2-branch-count">{done}/{tasks.length} 完成</span>
          <button type="button" className="v2-icon-btn" onClick={event => props.onMenu({ x: event.clientX, y: event.clientY, items: [...props.spaceMenu, { label: "新建分支", onSelect: () => props.onDialog({ kind: "newBranch", spaceId: space.id }) }] })}><MoreHorizontal size={15} /></button>
        </div>
        {branches.map((branch, index) => {
          const branchTasks = tasks.filter(t => t.spaceModuleId === branch.id);
          const branchDone = branchTasks.filter(t => t.status === "已完成").length;
          const branchMenu: MenuItem[] = [
            { label: "重命名分支", onSelect: () => props.onDialog({ kind: "renameBranch", branch }) },
            { label: "删除分支", danger: true, onSelect: () => props.onDialog({ kind: "deleteBranch", branch }) },
          ];
          return (
            <section key={branch.id} className="v2-list-branch">
              <div className="v2-list-branch-head">
                <span className="v2-dot" style={{ background: branchColor(index) }} />
                <span className="v2-list-branch-name">{branch.name}</span>
                <span className="v2-branch-count">{branchDone}/{branchTasks.length} 完成</span>
                <button type="button" className="v2-icon-btn" onClick={event => props.onMenu({ x: event.clientX, y: event.clientY, items: branchMenu })}><MoreHorizontal size={14} /></button>
              </div>
              <div className="v2-list-branch-tasks">
                {branchTasks.map(task => (
                  <TaskRow key={task.id} task={task} dateText={dateText(task)} selected={app.selectedTaskId === task.id}
                    onClick={() => app.selectTask(task.id)} onToggle={() => void app.toggleTaskDone(task)} />
                ))}
                <button type="button" className="v2-add-task v2-list-add" onClick={() => props.onDialog({ kind: "branchAddTask", spaceId: space.id, branchId: branch.id })}>＋ 添加任务</button>
              </div>
            </section>
          );
        })}
        {unassigned.length > 0 ? (
          <section className="v2-list-branch">
            <div className="v2-list-branch-head">
              <span className="v2-dot" style={{ background: "var(--text-tertiary)" }} />
              <span className="v2-list-branch-name">未分配分支</span>
              <span className="v2-branch-count">{unassigned.length} 个任务</span>
            </div>
            <div className="v2-list-branch-tasks">
              {unassigned.map(task => (
                <TaskRow key={task.id} task={task} dateText={dateText(task)} selected={app.selectedTaskId === task.id}
                  onClick={() => app.selectTask(task.id)} onToggle={() => void app.toggleTaskDone(task)} />
              ))}
            </div>
          </section>
        ) : null}
      </div>
      {uncategorized.length > 0 ? (
        <section className="v2-list-branch v2-uncategorized">
          <div className="v2-list-branch-head">
            <span className="v2-dot" style={{ background: "var(--text-tertiary)" }} />
            <span className="v2-list-branch-name">暂不分类</span>
            <span className="v2-branch-count">{uncategorized.length} 个任务</span>
          </div>
          <div className="v2-list-branch-tasks">
            {uncategorized.map(task => (
              <TaskRow key={task.id} task={task} dateText={dateText(task)} selected={app.selectedTaskId === task.id}
                onClick={() => app.selectTask(task.id)} onToggle={() => void app.toggleTaskDone(task)} />
            ))}
          </div>
        </section>
      ) : null}
    </div>
  );
}
