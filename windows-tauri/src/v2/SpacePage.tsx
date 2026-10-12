import { useEffect, useMemo, useRef, useState, useLayoutEffect } from "react";
import type * as React from "react";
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

  // ── 画布相机：缩放 / 平移 / 全览（仅视觉层，不改动任务数据）──
  const viewportRef = useRef<HTMLDivElement>(null);
  const worldRef = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState(1);
  const [pan, setPan] = useState({ x: 0, y: 0 });
  const scaleRef = useRef(1);
  const panRef = useRef({ x: 0, y: 0 });
  const [spaceDown, setSpaceDown] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [dropKey, setDropKey] = useState<string | null>(null);
  const [worldMetrics, setWorldMetrics] = useState<WorldMetrics | null>(null);
  const dragRef = useRef<{ pointerId: number; startX: number; startY: number; panX: number; panY: number } | null>(null);
  const spaceHeldRef = useRef(false);

  const setScaleBoth = (next: number) => { scaleRef.current = next; setScale(next); };
  const setPanBoth = (next: { x: number; y: number }) => { panRef.current = next; setPan(next); };

  // 以光标为锚点缩放：光标下方的世界点保持不动。
  const zoomAt = (clientX: number, clientY: number, nextScale: number) => {
    const viewport = viewportRef.current;
    if (!viewport) return;
    const s = clampScale(nextScale);
    const current = scaleRef.current;
    if (s === current) return;
    const rect = viewport.getBoundingClientRect();
    const mx = clientX - rect.left;
    const my = clientY - rect.top;
    const wx = (mx - panRef.current.x) / current;
    const wy = (my - panRef.current.y) / current;
    setScaleBoth(s);
    setPanBoth({ x: mx - wx * s, y: my - wy * s });
  };

  const zoomAroundCenter = (delta: number) => {
    const viewport = viewportRef.current;
    if (!viewport) return;
    const rect = viewport.getBoundingClientRect();
    zoomAt(rect.left + rect.width / 2, rect.top + rect.height / 2, scaleRef.current + delta);
  };

  const columnCount = branches.length + (unassigned.length > 0 ? 1 : 0);

  // Express both endpoints in the connector SVG's own coordinate system.
  // Subtracting the root card's offset displaced lines when the workspace widened.
  useLayoutEffect(() => {
    const compute = () => {
      const root = rootRef.current;
      const connector = connectorsRef.current;
      if (!root || !connector) return;
      const origin = connector.getBoundingClientRect();
      const rect = root.getBoundingClientRect();
      const zoom = scaleRef.current;
      const startX = (rect.left + rect.width / 2 - origin.left) / zoom;
      const startY = (rect.bottom - origin.top) / zoom;
      const next: string[] = [];
      for (let i = 0; i < columnCount; i++) {
        const col = columnRefs.current[i];
        if (!col) continue;
        const target = col.getBoundingClientRect();
        const endX = (target.left + target.width / 2 - origin.left) / zoom;
        const endY = (target.top - origin.top) / zoom;
        const midY = (startY + endY) / 2;
        next.push(`M ${startX} ${startY} C ${startX} ${midY}, ${endX} ${midY}, ${endX} ${endY}`);
      }
      setPaths(next);
    };
    compute();
    const observer = new ResizeObserver(compute);
    if (worldRef.current) observer.observe(worldRef.current);
    window.addEventListener("resize", compute);
    return () => { observer.disconnect(); window.removeEventListener("resize", compute); };
  }, [columnCount, branches.length, tasks.length, unassigned.length, scale]);

  // 测量世界与视口尺寸（逻辑坐标，除以缩放还原），供全览图使用。
  useLayoutEffect(() => {
    const world = worldRef.current;
    const viewport = viewportRef.current;
    if (!world || !viewport) return;
    const measure = () => {
      const vw = viewport.clientWidth;
      const vh = viewport.clientHeight;
      const worldRect = world.getBoundingClientRect();
      const s = scaleRef.current;
      const rel = (el: HTMLElement | null): Rect | null => {
        if (!el) return null;
        const r = el.getBoundingClientRect();
        return { x: (r.left - worldRect.left) / s, y: (r.top - worldRect.top) / s, w: r.width / s, h: r.height / s };
      };
      setWorldMetrics({
        width: world.offsetWidth,
        height: world.offsetHeight,
        viewportWidth: vw,
        viewportHeight: vh,
        root: rel(rootRef.current),
        columns: columnRefs.current.map(el => rel(el)).filter((r): r is Rect => r !== null),
      });
    };
    measure();
    const ro = new ResizeObserver(() => measure());
    ro.observe(world);
    ro.observe(viewport);
    return () => ro.disconnect();
  }, []);

  // 切换空间 / 首次挂载时把世界居中到视口。
  useLayoutEffect(() => {
    const world = worldRef.current;
    const viewport = viewportRef.current;
    if (!world || !viewport) return;
    const vw = viewport.clientWidth;
    const vh = viewport.clientHeight;
    const s = scaleRef.current;
    setPanBoth({
      x: (vw - world.offsetWidth * s) / 2,
      y: (vh - world.offsetHeight * s) / 2,
    });
  }, [space.id]);

  // 滚轮：Ctrl / 触控板捏合 = 缩放；普通滚动（含双指滚动）= 平移。
  useEffect(() => {
    const viewport = viewportRef.current;
    if (!viewport) return;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      if (e.ctrlKey) {
        const factor = e.deltaY < 0 ? 1.06 : 1 / 1.06;
        zoomAt(e.clientX, e.clientY, scaleRef.current * factor);
      } else {
        setPanBoth({ x: panRef.current.x - e.deltaX, y: panRef.current.y - e.deltaY });
      }
    };
    viewport.addEventListener("wheel", onWheel, { passive: false });
    return () => viewport.removeEventListener("wheel", onWheel);
  }, []);

  // 键盘：Ctrl/Cmd + / − / 0 缩放；Space 按住 + 拖拽 = 平移。
  useEffect(() => {
    const isEditable = (el: EventTarget | null) => {      if (!(el instanceof HTMLElement)) return false;
      return el.tagName === "INPUT" || el.tagName === "TEXTAREA" || el.tagName === "SELECT" || el.isContentEditable;
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (isEditable(e.target)) return;
      if (e.ctrlKey || e.metaKey) {
        if (e.key === "+" || e.key === "=") { e.preventDefault(); zoomAroundCenter(0.1); }
        else if (e.key === "-" || e.key === "_") { e.preventDefault(); zoomAroundCenter(-0.1); }
        else if (e.key === "0") { e.preventDefault(); setScaleBoth(1); }
        return;
      }
      if (e.code === "Space") {
        const t = e.target instanceof HTMLElement ? e.target : null;
        const interactive = t && (t.tagName === "BUTTON" || t.tagName === "A" || t.tagName === "LABEL"
          || t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.tagName === "SELECT");
        if (interactive || t?.isContentEditable) return;
        e.preventDefault();
        spaceHeldRef.current = true;
        setSpaceDown(true);
      }
    };
    const onKeyUp = (e: KeyboardEvent) => {
      if (e.code === "Space") { spaceHeldRef.current = false; setSpaceDown(false); }
    };
    window.addEventListener("keydown", onKeyDown);
    window.addEventListener("keyup", onKeyUp);
    return () => { window.removeEventListener("keydown", onKeyDown); window.removeEventListener("keyup", onKeyUp); };
  }, []);

  // 拖拽结束（含取消）时清理列高亮。
  useEffect(() => {
    const clear = () => setDropKey(null);
    window.addEventListener("dragend", clear);
    window.addEventListener("drop", clear);
    return () => { window.removeEventListener("dragend", clear); window.removeEventListener("drop", clear); };
  }, []);

  // 指针平移：中键 或 Space+左键 拖动。
  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    const isMiddle = e.button === 1;
    const isSpaceDrag = e.button === 0 && spaceHeldRef.current;
    if (!isMiddle && !isSpaceDrag) return;
    e.preventDefault();
    e.currentTarget.setPointerCapture(e.pointerId);
    dragRef.current = { pointerId: e.pointerId, startX: e.clientX, startY: e.clientY, panX: panRef.current.x, panY: panRef.current.y };
    setDragging(true);
  };
  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag || drag.pointerId !== e.pointerId) return;
    e.preventDefault();
    setPanBoth({ x: drag.panX + (e.clientX - drag.startX), y: drag.panY + (e.clientY - drag.startY) });
  };
  const endPointerDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current || dragRef.current.pointerId !== e.pointerId) return;
    dragRef.current = null;
    setDragging(false);
  };

  // 拖拽任务到分支列 / 未分配列。
  const handleDropTask = (taskId: string, branchId: string | null) => {
    const task = tasks.find(t => t.id === taskId);
    if (!task) return;
    if ((task.spaceModuleId ?? null) === branchId) return;
    if (branchId) void app.assignTasksToBranch([taskId], space.id, branchId);
    else void app.updateTask({ ...task, spaceModuleId: null });
  };
  const handleMinimapNavigate = (wx: number, wy: number) => {
    const m = worldMetrics;
    if (!m) return;
    const s = scaleRef.current;
    setPanBoth({ x: m.viewportWidth / 2 - wx * s, y: m.viewportHeight / 2 - wy * s });
  };

  const columns: ({ branch: SpaceModuleV2 | null; tasks: TaskV2[] })[] = [
    ...branches.map(branch => ({ branch, tasks: tasks.filter(t => t.spaceModuleId === branch.id) })),
    ...(unassigned.length > 0 ? [{ branch: null, tasks: unassigned }] : []),
  ];

  return (
    <div
      ref={viewportRef}
      className="v2-canvas-scroll"
      style={{
        position: "relative",
        overflow: "hidden",
        touchAction: "none",
        userSelect: "none",
        cursor: dragging ? "grabbing" : spaceDown ? "grab" : "default",
      }}
      onPointerDown={handlePointerDown}
      onPointerMove={handlePointerMove}
      onPointerUp={endPointerDrag}
      onPointerCancel={endPointerDrag}
      onMouseDown={event => { if (event.button === 1) event.preventDefault(); }}
      onAuxClick={event => event.preventDefault()}
    >
      <div
        ref={worldRef}
        className="v2-canvas"
        style={{
          position: "relative",
          transformOrigin: "0 0",
          transform: `translate(${pan.x}px, ${pan.y}px) scale(${scale})`,
        }}
      >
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
            {paths.map((d, i) => {
              const endpoint = d.substring(d.lastIndexOf(",") + 1).trim().split(" ").map(Number);
              return <circle key={`dot-${i}`} cx={endpoint[0]} cy={endpoint[1]} r={3} fill={connectorColor} />;
            })}
          </svg>
        </div>
        <div className="v2-canvas-columns">
          {columns.map((column, index) => (
            <BranchColumn key={column.branch?.id ?? "__unassigned"} refEl={el => { columnRefs.current[index] = el; }}
              column={column} index={index} space={space} onDialog={props.onDialog} onMenu={props.onMenu} onNewTask={props.onNewTask}
              dropActive={dropKey === (column.branch?.id ?? "__unassigned")} onDropKey={setDropKey} onDropTask={handleDropTask} />
          ))}
          <button type="button" className="v2-add-branch" onClick={() => props.onDialog({ kind: "newBranch", spaceId: space.id })}>
            <Plus size={15} /> 添加分支
          </button>
        </div>
      </div>
      <div style={{
        position: "absolute", top: 12, left: 12, zIndex: 20,
        display: "flex", alignItems: "center", gap: 2, padding: 3,
        background: "var(--card-background)", border: "1px solid var(--card-border)", borderRadius: 9,
        boxShadow: "0 2px 10px rgba(0,0,0,0.08)",
      }}>
        <button type="button" title="缩小（Ctrl+-）" onClick={() => zoomAroundCenter(-0.1)}
          style={{ width: 24, height: 24, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 6, color: "var(--text-secondary)", fontSize: 16, lineHeight: 1 }}>−</button>
        <button type="button" title="放大（Ctrl++）" onClick={() => zoomAroundCenter(0.1)}
          style={{ width: 24, height: 24, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 6, color: "var(--text-secondary)", fontSize: 16, lineHeight: 1 }}>+</button>
        <button type="button" title="重置为 100%（Ctrl+0）" onClick={() => setScaleBoth(1)}
          style={{ height: 24, minWidth: 44, padding: "0 6px", borderRadius: 6, color: "var(--text-secondary)", fontSize: 11, fontVariantNumeric: "tabular-nums" }}>{Math.round(scale * 100)}%</button>
      </div>
      {worldMetrics ? (
        <CanvasMinimap metrics={worldMetrics} scale={scale} pan={pan} onNavigate={handleMinimapNavigate} />
      ) : null}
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
  dropActive: boolean;
  onDropKey: (key: string | null) => void;
  onDropTask: (taskId: string, branchId: string | null) => void;
}) {
  const app = useApp();
  const { column, index, space } = props;
  const color = column.branch ? branchColor(index) : "var(--text-tertiary)";
  const doneCount = column.tasks.filter(t => t.status === "已完成").length;
  const branchMenu: MenuItem[] = column.branch ? [
    { label: "重命名分支", onSelect: () => props.onDialog({ kind: "renameBranch", branch: column.branch! }) },
    { label: "删除分支", danger: true, onSelect: () => props.onDialog({ kind: "deleteBranch", branch: column.branch! }) },
  ] : [];

  const dropKey = column.branch?.id ?? "__unassigned";
  const handleDragOver = (e: React.DragEvent<HTMLElement>) => {
    e.preventDefault();
    e.dataTransfer.dropEffect = "move";
    props.onDropKey(dropKey);
  };
  const handleDragLeave = (e: React.DragEvent<HTMLElement>) => {
    if (!e.currentTarget.contains(e.relatedTarget as Node)) props.onDropKey(null);
  };
  const handleDrop = (e: React.DragEvent<HTMLElement>) => {
    e.preventDefault();
    props.onDropKey(null);
    const taskId = e.dataTransfer.getData("text/plain");
    if (taskId) props.onDropTask(taskId, column.branch?.id ?? null);
  };

  return (
    <div
      className="v2-branch-column"
      style={{
        background: `color-mix(in srgb, ${color} ${props.dropActive ? 14 : 6}%, transparent)`,
        outline: props.dropActive ? `1.5px solid ${color}` : "1.5px solid transparent",
        outlineOffset: -1,
        transition: "background 0.15s ease-out, outline-color 0.15s ease-out",
      }}
      onDragOver={handleDragOver}
      onDragLeave={handleDragLeave}
      onDrop={handleDrop}
    >
      <div ref={props.refEl} className="v2-branch-head" onDragOver={handleDragOver} onDragLeave={handleDragLeave} onDrop={handleDrop}>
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
        {column.tasks.map(task => (
          <MiniTaskCard key={task.id} task={task}
            onDragStart={e => { e.dataTransfer.setData("text/plain", task.id); e.dataTransfer.effectAllowed = "move"; }}
            onDragOver={handleDragOver} onDragLeave={handleDragLeave} onDrop={handleDrop} />
        ))}
      </div>
      {column.branch ? (
        <button type="button" className="v2-add-task" onClick={() => props.onDialog({ kind: "branchAddTask", spaceId: space.id, branchId: column.branch!.id })}
          onDragOver={handleDragOver} onDragLeave={handleDragLeave} onDrop={handleDrop}>＋ 添加任务</button>
      ) : null}
    </div>
  );
}

function MiniTaskCard(props: {
  task: TaskV2;
  onDragStart?: (e: React.DragEvent<HTMLDivElement>) => void;
  onDragOver?: (e: React.DragEvent<HTMLDivElement>) => void;
  onDragLeave?: (e: React.DragEvent<HTMLDivElement>) => void;
  onDrop?: (e: React.DragEvent<HTMLDivElement>) => void;
}) {
  const app = useApp();
  const task = props.task;
  const done = task.status === "已完成";
  const isToday = task.end === todayStr();
  return (
    <div
      className={`v2-mini-card${app.selectedTaskId === task.id ? " selected" : ""}`}
      onClick={() => app.selectTask(task.id)}
      onContextMenu={event => { event.preventDefault(); event.stopPropagation(); }}
      draggable
      onDragStart={props.onDragStart}
      onDragOver={props.onDragOver}
      onDragLeave={props.onDragLeave}
      onDrop={props.onDrop}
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

// ── 画布全览（minimap）──

interface Rect { x: number; y: number; w: number; h: number; }
interface WorldMetrics {
  width: number; height: number;
  viewportWidth: number; viewportHeight: number;
  root: Rect | null; columns: Rect[];
}

function clampScale(value: number): number { return Math.min(1.6, Math.max(0.5, value)); }

/** 右下角小地图：以逻辑坐标绘制根卡与分支列的缩略轮廓，并标出当前视口。 */
function CanvasMinimap(props: {
  metrics: WorldMetrics;
  scale: number;
  pan: { x: number; y: number };
  onNavigate: (x: number, y: number) => void;
}) {
  const elRef = useRef<HTMLDivElement>(null);
  const dragRef = useRef<{ pointerId: number } | null>(null);
  const { metrics, scale, pan } = props;
  const drawW = 130;
  const drawH = 76;
  const pad = Math.max(30, Math.min(metrics.width, metrics.height) * 0.12);
  const worldRect = { x: -pad, y: -pad, w: metrics.width + pad * 2, h: metrics.height + pad * 2 };
  const mapScale = Math.min(drawW / worldRect.w, drawH / worldRect.h);
  const mapRect = (r: Rect): Rect => ({ x: (r.x - worldRect.x) * mapScale, y: (r.y - worldRect.y) * mapScale, w: r.w * mapScale, h: r.h * mapScale });
  const vp = mapRect({ x: -pan.x / scale, y: -pan.y / scale, w: metrics.viewportWidth / scale, h: metrics.viewportHeight / scale });
  const root = metrics.root ? mapRect(metrics.root) : null;
  const cols = metrics.columns.map(mapRect);

  const navigate = (clientX: number, clientY: number) => {
    const el = elRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const mx = clientX - rect.left - 10;
    const my = clientY - rect.top - 10;
    props.onNavigate(worldRect.x + mx / mapScale, worldRect.y + my / mapScale);
  };

  return (
    <div
      ref={elRef}
      title="画布全览：点击或拖动可定位视口"
      style={{
        position: "absolute", right: 16, bottom: 16, zIndex: 20,
        width: 150, height: 96, padding: 10,
        background: "var(--card-background)", border: "1px solid var(--card-border)",
        borderRadius: 10, boxShadow: "0 4px 14px rgba(0,0,0,0.12)",
        cursor: "crosshair", touchAction: "none",
      }}
      onPointerDown={e => {
        e.preventDefault();
        e.stopPropagation();
        e.currentTarget.setPointerCapture(e.pointerId);
        dragRef.current = { pointerId: e.pointerId };
        navigate(e.clientX, e.clientY);
      }}
      onPointerMove={e => { if (dragRef.current?.pointerId === e.pointerId) navigate(e.clientX, e.clientY); }}
      onPointerUp={e => { if (dragRef.current?.pointerId === e.pointerId) dragRef.current = null; }}
      onPointerCancel={e => { if (dragRef.current?.pointerId === e.pointerId) dragRef.current = null; }}
    >
      <div style={{ position: "relative", width: drawW, height: drawH, overflow: "hidden" }}>
        {root ? <div style={{ position: "absolute", left: root.x, top: root.y, width: root.w, height: root.h, borderRadius: 2, background: "var(--accent)", opacity: 0.42 }} /> : null}
        {cols.map((c, i) => (
          <div key={i} style={{
            position: "absolute", left: c.x, top: c.y, width: c.w, height: c.h, borderRadius: 2,
            background: i === cols.length - 1 ? "var(--text-tertiary)" : "var(--accent)",
            opacity: i === cols.length - 1 ? 0.28 : 0.3,
          }} />
        ))}
        <div style={{
          position: "absolute", left: vp.x, top: vp.y, width: vp.w, height: vp.h, borderRadius: 3,
          border: "1.5px solid var(--accent)", background: "color-mix(in srgb, var(--accent) 10%, transparent)",
        }} />
      </div>
    </div>
  );
}
