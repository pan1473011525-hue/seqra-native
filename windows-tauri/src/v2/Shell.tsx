import { useEffect, useMemo, useRef, useState } from "react";
import { BarChart3, CalendarDays, CheckSquare, Plus, Search, Settings, Sun, Trash2 } from "lucide-react";
import { useApp, type Route } from "./store";
import { spaceColor } from "./theme";
import { SpaceIcon } from "./spaceIcons";
import { TaskDetailOverlay } from "./TaskDetailOverlay";
import { TodayPage } from "./TodayPage";
import { CyclePage } from "./CyclePage";
import { TaskPage } from "./TaskPage";
import { SpacePage } from "./SpacePage";
import { DataPage } from "./DataPage";
import { TrashPage } from "./TrashPage";
import { SettingsPage } from "./SettingsPage";
import { TaskSheet } from "./TaskSheet";
import { SpaceCreateSheet } from "./SpaceSheets";

const brandIconUrl = new URL("../assets/seqra-icon.png", import.meta.url).href;

const navItems: { route: Route; label: string; icon: typeof Sun }[] = [
  { route: "today", label: "今日", icon: Sun },
  { route: "cycle", label: "周期", icon: CalendarDays },
  { route: "task", label: "任务", icon: CheckSquare },
  { route: "data", label: "数据", icon: BarChart3 },
];
const pageTitles: Record<Route, string> = { today: "今日", cycle: "周期", task: "任务", space: "空间", data: "数据", trash: "回收站", settings: "设置" };

type SheetState = null | { kind: "task"; taskId?: string; spaceId?: string | null; branchId?: string | null; start?: string } | { kind: "space" };

export function Shell() {
  const app = useApp();
  const [sheet, setSheet] = useState<SheetState>(null);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.defaultPrevented) return;
      const modifier = event.metaKey || event.ctrlKey;
      const editing = event.target instanceof Element && !!event.target.closest('input, textarea, select, [contenteditable="true"]');
      if (!app.loaded || sheet || document.querySelector('[role="dialog"], [role="menu"]')) return;
      if (modifier && event.key.toLowerCase() === "f") {
        event.preventDefault(); document.querySelector<HTMLInputElement>('.v2-search input')?.focus(); return;
      }
      if (modifier && event.key === "," && !sheet) { event.preventDefault(); app.navigate("settings"); return; }
      if (modifier && event.key.toLowerCase() === "n") {
        event.preventDefault();
        setSheet({ kind: "task", spaceId: app.route === "space" ? app.selectedSpaceId : null, start: app.route === "today" ? app.todayDate : app.route === "cycle" ? app.cycleAnchor : undefined });
      }
      if (!editing && modifier && event.key.toLowerCase() === "z" && !event.shiftKey) {
        event.preventDefault();
        if (app.canUndo) void app.undo();
      }
      if (!editing && modifier && ((event.key.toLowerCase() === "z" && event.shiftKey) || event.key.toLowerCase() === "y")) {
        event.preventDefault();
        if (app.canRedo) void app.redo();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [app, sheet]);

  useEffect(() => {
    const onEdit = (event: Event) => {
      const id = (event as CustomEvent<string>).detail;
      const task = app.data.tasks.find(task => task.id === id && !task.deletedAt);
      if (!task) return;
      setSheet({ kind: "task", taskId: id });
    };
    window.addEventListener("seqra:edit-task", onEdit);
    return () => window.removeEventListener("seqra:edit-task", onEdit);
  }, [app]);

  const editingTask = sheet?.kind === "task" && sheet.taskId ? app.data.tasks.find(t => t.id === sheet.taskId && !t.deletedAt) : undefined;
  useEffect(() => {
    if (sheet?.kind === "task" && sheet.taskId && !editingTask) setSheet(null);
  }, [sheet, editingTask]);
  const inlineEditing = !!editingTask && !editingTask.parentTaskId && editingTask.id === app.selectedTaskId;

  return (
    <div className="v2-shell" onContextMenu={event => event.preventDefault()}>
      <Sidebar onNewSpace={() => setSheet({ kind: "space" })} />
      <div className="v2-workspace">
        <header className="v2-header">
          <h1 className="v2-header-title">{app.route === "space" ? !app.selectedSpaceId ? "我的空间" : app.spaceViewMode === "list" ? app.spaceById(app.selectedSpaceId)?.name ?? "空间" : "空间" : pageTitles[app.route]}</h1>
          {app.route !== "settings" ? <div className="v2-header-controls">
            <SearchBox />
            {app.route !== "trash" ? <button type="button" className="v2-btn v2-btn-primary v2-new-task-btn" disabled={!app.loaded} onClick={() => setSheet({ kind: "task", spaceId: app.route === "space" ? app.selectedSpaceId : null, start: app.route === "today" ? app.todayDate : app.route === "cycle" ? app.cycleAnchor : undefined })}>
              <Plus size={14} /> 新建任务
            </button> : null}
          </div> : null}
        </header>
        <div className="v2-divider" />
        <main className="v2-main">
          {!app.loaded ? <div className="v2-empty"><p>正在读取本机数据</p><button className="v2-btn v2-btn-secondary" onClick={() => void app.reload()}>重新读取</button></div> : app.route === "today" ? <TodayPage />
            : app.route === "cycle" ? <CyclePage />
            : app.route === "task" ? <TaskPage onNewTask={() => setSheet({ kind: "task" })} />
            : app.route === "space" ? <SpacePage onNewTask={(spaceId, branchId) => setSheet({ kind: "task", spaceId, branchId })} />
            : app.route === "data" ? <DataPage />
            : app.route === "trash" ? <TrashPage />
            : <SettingsPage />}
        </main>
      </div>
      <TaskDetailOverlay hidden={sheet !== null && !inlineEditing} editingTask={inlineEditing ? editingTask : undefined} onFinishEdit={() => setSheet(null)} />
      {app.toast ? <div className={`v2-toast${app.toast.kind === "error" ? " v2-toast-error" : ""}`} role={app.toast.kind === "error" ? "alert" : "status"}>{app.toast.message}</div> : null}
      {sheet?.kind === "task" && !inlineEditing && (!sheet.taskId || editingTask) ? (
        <TaskSheet
          task={editingTask}
          defaultSpaceId={sheet.spaceId}
          defaultBranchId={sheet.branchId}
          defaultStart={sheet.start}
          onClose={() => setSheet(null)}
        />
      ) : null}
      {sheet?.kind === "space" ? <SpaceCreateSheet onClose={() => setSheet(null)} onCreated={id => app.selectSpace(id)} /> : null}
    </div>
  );
}

function Sidebar(props: { onNewSpace: () => void }) {
  const app = useApp();
  const spaces = app.data.spaces.filter(s => !s.deletedAt);
  return (
    <aside className="v2-sidebar">
      <div className="v2-brand">
        <img src={brandIconUrl} alt="序格" className="v2-brand-icon" />
        <span className="v2-brand-name">序格 <span>Seqra</span></span>
      </div>
      <nav className="v2-nav">
        {navItems.map(item => (
          <button key={item.route} type="button"
            className={`v2-nav-item${app.route === item.route ? " selected" : ""}`}
            onClick={() => app.navigate(item.route)}>
            <item.icon size={17} />
            <span>{item.label}</span>
          </button>
        ))}
      </nav>
      <div className="v2-sidebar-spaces">
        <div className="v2-sidebar-spaces-head">
          <button type="button" className="v2-sidebar-section-title v2-sidebar-section-link" onClick={() => { app.navigate("space"); app.selectSpace(null); }}>我的空间</button>
          <button type="button" className="v2-icon-btn v2-add-space-btn" onClick={props.onNewSpace} aria-label="新建空间"><Plus size={13} /></button>
        </div>
        <div className="v2-sidebar-space-list">
          {spaces.map(space => (
            <button key={space.id} type="button"
              className={`v2-space-item${app.route === "space" && app.selectedSpaceId === space.id ? " selected" : ""}`}
              onClick={() => app.selectSpace(space.id)}>
              <span className="v2-space-item-icon" style={{ color: space.color ?? spaceColor(app.spaceIndex(space.id)) }}><SpaceIcon id={space.icon} size={13} /></span>
              <span className="v2-space-item-name">{space.name}</span>
            </button>
          ))}
        </div>
      </div>
      <div className="v2-sidebar-spacer" />
      <div className="v2-sidebar-bottom">
        <button type="button" className={`v2-bottom-btn${app.route === "settings" ? " selected" : ""}`} onClick={() => app.navigate("settings")}>
          <Settings size={12} /><span>设置</span>
        </button>
        <button type="button" className={`v2-bottom-btn${app.route === "trash" ? " selected" : ""}`} onClick={() => app.navigate("trash")}>
          <Trash2 size={12} /><span>回收站</span>
        </button>
      </div>
    </aside>
  );
}

function SearchBox() {
  const app = useApp();
  const [query, setQuery] = useState("");
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);

  const results = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return [];
    return app.executionTasks
      .filter(t => [t.title, t.note, t.owner].join(" ").toLowerCase().includes(q))
      .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))
      .slice(0, 10);
  }, [query, app.executionTasks]);

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => { if (!rootRef.current?.contains(event.target as Node)) setOpen(false); };
    window.addEventListener("mousedown", onDown);
    return () => window.removeEventListener("mousedown", onDown);
  }, [open]);

  const pick = (taskId: string) => {
    app.navigate("task");
    app.selectTask(taskId);
    setQuery("");
    setOpen(false);
  };

  return (
    <div ref={rootRef} className="v2-search">
      <Search size={13} className="v2-search-icon" />
      <input
        value={query} placeholder="搜索任务" aria-label="搜索任务"
        onChange={event => { setQuery(event.target.value); setOpen(true); }}
        onFocus={() => setOpen(true)}
        onKeyDown={event => { if (event.key === "Escape") { event.stopPropagation(); setOpen(false); setQuery(""); } if (event.key === "Enter" && results[0]) pick(results[0].id); }}
      />
      {open && query.trim() ? (
        <div className="v2-search-panel">
          {results.length === 0 ? <div className="v2-search-empty">未找到匹配任务</div> : results.map(task => {
            const space = app.spaceById(task.spaceId);
            return (
              <button key={task.id} type="button" className="v2-search-row" onClick={() => pick(task.id)}>
                <span className="v2-search-title">{task.title}</span>
                <span className="v2-search-space">{space?.name ?? "暂不分类"}</span>
              </button>
            );
          })}
        </div>
      ) : null}
    </div>
  );
}
