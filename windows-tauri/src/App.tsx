import { FormEvent, useEffect, useMemo, useState } from "react";
import {
  ArchiveRestore,
  CalendarDays,
  Check,
  ChevronLeft,
  ChevronRight,
  CirclePlus,
  Edit3,
  GripVertical,
  LayoutGrid,
  Plus,
  RotateCcw,
  Search,
  Trash2,
  X,
} from "lucide-react";
import { plannerRepository } from "./repositories/plannerRepository";
import type { DensityMode, NoteColor, PlannerData, PlannerTask, QuickView, TaskPriority, TaskStatus, ViewMode } from "./types";

const viewModes: ViewMode[] = ["周", "月", "季度", "全览"];
const quickViews: { value: QuickView; icon: typeof LayoutGrid; label: string }[] = [
  { value: "当前周期", icon: LayoutGrid, label: "当前周期" },
  { value: "过往任务", icon: RotateCcw, label: "过往任务" },
  { value: "已完成", icon: Check, label: "已完成" },
  { value: "回收站", icon: Trash2, label: "回收站" },
];
const priorities: TaskPriority[] = ["高", "中", "低"];
const statuses: TaskStatus[] = ["待开始", "规划中", "推进中", "已完成"];
const noteColors: NoteColor[] = ["paper", "sage", "sky", "lavender", "peach", "wheat"];
const emptyTask = (modules: string[]): PlannerTask => ({
  id: crypto.randomUUID(),
  title: "",
  module: modules[0] ?? "其他",
  owner: "我",
  start: todayString(),
  end: todayString(),
  order: Date.now(),
  priority: "中",
  status: "待开始",
  noteColor: "paper",
  note: "",
  deletedAt: null,
});

export function App() {
  const [data, setData] = useState<PlannerData>({ tasks: [], modules: [] });
  const [viewMode, setViewMode] = useState<ViewMode>("周");
  const [quickView, setQuickView] = useState<QuickView>("当前周期");
  const [density, setDensity] = useState<DensityMode>("overview");
  const [selectedModule, setSelectedModule] = useState("全部");
  const [search, setSearch] = useState("");
  const [selectedDate, setSelectedDate] = useState(todayString());
  const [editingTask, setEditingTask] = useState<PlannerTask | null>(null);
  const [draggingTaskID, setDraggingTaskID] = useState<string | null>(null);

  useEffect(() => {
    plannerRepository.loadPlannerData().then(setData).catch((error) => {
      console.error("[PlannerRepository] load failed", error);
    });
  }, []);

  async function commit(next: PlannerData) {
    setData(next);
    await plannerRepository.savePlannerData(next);
  }

  const weekDays = useMemo(() => makeWeekDays(selectedDate), [selectedDate]);
  const visibleTasks = useMemo(() => {
    const query = search.trim().toLowerCase();
    return data.tasks
      .filter((task) => filterQuickView(task, quickView))
      .filter((task) => selectedModule === "全部" || task.module === selectedModule)
      .filter((task) => viewMode === "全览" || isTaskInScope(task, selectedDate, viewMode))
      .filter((task) => !query || [task.title, task.module, task.owner, task.status, task.note].join(" ").toLowerCase().includes(query))
      .sort((left, right) => left.order - right.order);
  }, [data.tasks, quickView, search, selectedDate, selectedModule, viewMode]);

  const activeCount = visibleTasks.filter((task) => task.status === "推进中").length;
  const doneCount = visibleTasks.filter((task) => task.status === "已完成").length;

  async function saveTask(task: PlannerTask) {
    const normalized = { ...task, end: task.end < task.start ? task.start : task.end };
    const exists = data.tasks.some((item) => item.id === normalized.id);
    const nextTasks = exists ? data.tasks.map((item) => (item.id === normalized.id ? normalized : item)) : [...data.tasks, normalized];
    const nextModules = unique([...data.modules, normalized.module]);
    await commit({ tasks: nextTasks, modules: nextModules });
    setEditingTask(null);
  }

  async function softDeleteTask(task: PlannerTask) {
    await commit({ ...data, tasks: data.tasks.map((item) => (item.id === task.id ? { ...item, deletedAt: new Date().toISOString() } : item)) });
  }

  async function restoreTask(task: PlannerTask) {
    await commit({ ...data, tasks: data.tasks.map((item) => (item.id === task.id ? { ...item, deletedAt: null } : item)) });
  }

  async function permanentlyDeleteTask(task: PlannerTask) {
    await commit({ ...data, tasks: data.tasks.filter((item) => item.id !== task.id) });
  }

  async function addModule() {
    const name = window.prompt("新增模块名称")?.trim();
    if (!name || data.modules.includes(name)) return;
    await commit({ ...data, modules: [...data.modules, name] });
  }

  async function renameModule(name: string) {
    const nextName = window.prompt("重命名模块", name)?.trim();
    if (!nextName || nextName === name || data.modules.includes(nextName)) return;
    await commit({
      modules: data.modules.map((module) => (module === name ? nextName : module)),
      tasks: data.tasks.map((task) => (task.module === name ? { ...task, module: nextName } : task)),
    });
    if (selectedModule === name) setSelectedModule(nextName);
  }

  async function deleteModule(name: string) {
    if (!window.confirm(`删除模块“${name}”？该模块下任务会移动到“其他”。`)) return;
    const modules = unique(data.modules.filter((module) => module !== name).concat("其他"));
    await commit({
      modules,
      tasks: data.tasks.map((task) => (task.module === name ? { ...task, module: "其他" } : task)),
    });
    if (selectedModule === name) setSelectedModule("全部");
  }

  async function moveTask(task: PlannerTask, direction: -1 | 1) {
    const index = visibleTasks.findIndex((item) => item.id === task.id);
    const target = visibleTasks[index + direction];
    if (!target) return;
    await commit({
      ...data,
      tasks: data.tasks.map((item) => {
        if (item.id === task.id) return { ...item, order: target.order };
        if (item.id === target.id) return { ...item, order: task.order };
        return item;
      }),
    });
  }

  async function dropOnTask(target: PlannerTask) {
    if (!draggingTaskID || draggingTaskID === target.id) return;
    const dragging = visibleTasks.find((task) => task.id === draggingTaskID);
    if (!dragging) return;
    await commit({
      ...data,
      tasks: data.tasks.map((item) => {
        if (item.id === dragging.id) return { ...item, order: target.order - 0.5 };
        return item;
      }).sort((left, right) => left.order - right.order).map((item, index) => ({ ...item, order: (index + 1) * 10 })),
    });
    setDraggingTaskID(null);
  }

  return (
    <main className="app-shell">
      <aside className="sidebar" aria-label="序格导航">
        <Brand />
        <section className="side-section">
          <h2>周期视图</h2>
          <div className="segmented" role="group" aria-label="周期视图">
            {viewModes.map((mode) => (
              <button key={mode} className={viewMode === mode ? "selected" : ""} onClick={() => setViewMode(mode)}>{mode}</button>
            ))}
          </div>
        </section>

        <section className="side-section calendar-panel">
          <h2>国历周期</h2>
          <strong>{formatPeriod(selectedDate, viewMode)}</strong>
          <div className="date-nav">
            <button aria-label="上一周期" onClick={() => setSelectedDate(shiftDate(selectedDate, viewMode, -1))}><ChevronLeft size={22} /></button>
            <button onClick={() => setSelectedDate(todayString())}>回到今天</button>
            <button aria-label="下一周期" onClick={() => setSelectedDate(shiftDate(selectedDate, viewMode, 1))}><ChevronRight size={22} /></button>
          </div>
        </section>

        <section className="side-section">
          <h2>快速查看</h2>
          <div className="quick-actions">
            {quickViews.map(({ value, icon: Icon, label }) => (
              <button key={value} title={label} aria-label={label} className={quickView === value ? "selected" : ""} onClick={() => setQuickView(value)}>
                <Icon size={18} />
              </button>
            ))}
          </div>
        </section>

        <section className="side-section">
          <h2>搜索</h2>
          <label className="search-field">
            <Search size={17} />
            <input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="搜索工作、模块、便签" />
          </label>
        </section>

        <section className="side-section modules-section">
          <div className="section-row">
            <h2>模块</h2>
            <button className="icon-button" title="新增模块" aria-label="新增模块" onClick={addModule}><Plus size={17} /></button>
          </div>
          <ModuleButton name="全部" count={data.tasks.filter((task) => !task.deletedAt).length} selected={selectedModule === "全部"} onClick={setSelectedModule} />
          {data.modules.map((module) => (
            <ModuleButton
              key={module}
              name={module}
              count={data.tasks.filter((task) => task.module === module && !task.deletedAt).length}
              selected={selectedModule === module}
              onClick={setSelectedModule}
              onRename={renameModule}
              onDelete={deleteModule}
            />
          ))}
        </section>
      </aside>

      <section className="workspace">
        <header className="workspace-header">
          <h1>{viewMode === "周" ? "本周工作" : `${viewMode}工作`}</h1>
          <nav className="week-strip" aria-label="周日期">
            {weekDays.map(({ label, value, day }) => (
              <button key={value} className={selectedDate === value ? "selected" : ""} onClick={() => setSelectedDate(value)}>
                <span>{label}</span>
                <strong>{day}</strong>
              </button>
            ))}
          </nav>
          <div className="header-controls">
            <div className="density-switch" role="group" aria-label="任务卡片密度">
              <button className={density === "overview" ? "selected" : ""} onClick={() => setDensity("overview")}>速览</button>
              <button className={density === "default" ? "selected" : ""} onClick={() => setDensity("default")}>默认</button>
            </div>
            <label className="date-picker">
              <CalendarDays size={17} />
              <span>指定日期</span>
              <input type="date" value={selectedDate} onChange={(event) => setSelectedDate(event.target.value)} />
            </label>
          </div>
        </header>

        <section className="summary-bar" aria-label="周期总结">
          <Metric label="周期工作" value={visibleTasks.length} />
          <Metric label="推进中" value={activeCount} />
          <Metric label="已完成" value={doneCount} />
          <div className="summary-copy">
            <span>总结</span>
            <p>{viewMode}排期共 {visibleTasks.length} 项任务，覆盖 {selectedModule === "全部" ? unique(visibleTasks.map((task) => task.module)).join("、") || "暂无模块" : selectedModule}。推进中 {activeCount} 项，已完成 {doneCount} 项。</p>
          </div>
        </section>

        <section className={`task-grid ${density}`} aria-label="任务列表">
          {visibleTasks.length === 0 ? <EmptyState onAdd={() => setEditingTask(emptyTask(data.modules))} /> : null}
          {visibleTasks.map((task) => (
            <TaskCard
              key={task.id}
              task={task}
              density={density}
              quickView={quickView}
              onEdit={setEditingTask}
              onDelete={softDeleteTask}
              onRestore={restoreTask}
              onPermanentDelete={permanentlyDeleteTask}
              onMove={moveTask}
              onDragStart={setDraggingTaskID}
              onDrop={dropOnTask}
            />
          ))}
        </section>

        <button className="floating-add" title="新增任务" aria-label="新增任务" onClick={() => setEditingTask(emptyTask(data.modules))}>
          <CirclePlus size={24} />
        </button>
      </section>

      {editingTask ? <TaskDialog task={editingTask} modules={data.modules} onCancel={() => setEditingTask(null)} onSave={saveTask} /> : null}
    </main>
  );
}

function Brand() {
  return (
    <div className="brand">
      <div className="brand-mark" aria-hidden="true">马</div>
      <div>
        <strong>序格</strong>
        <span>Windows Tauri 版</span>
      </div>
    </div>
  );
}

function ModuleButton(props: { name: string; count: number; selected: boolean; onClick: (name: string) => void; onRename?: (name: string) => void; onDelete?: (name: string) => void }) {
  return (
    <div className={`module-row ${props.selected ? "selected" : ""}`}>
      <button className="module-main" onClick={() => props.onClick(props.name)}>
        <span>{props.name}</span>
        <strong>{props.count}</strong>
      </button>
      {props.name !== "全部" ? (
        <span className="module-actions">
          <button title="重命名模块" onClick={() => props.onRename?.(props.name)}><Edit3 size={13} /></button>
          <button title="删除模块" onClick={() => props.onDelete?.(props.name)}><X size={13} /></button>
        </span>
      ) : null}
    </div>
  );
}

function Metric(props: { label: string; value: number }) {
  return (
    <div className="metric">
      <span>{props.label}</span>
      <strong>{props.value}</strong>
    </div>
  );
}

function TaskCard(props: {
  task: PlannerTask;
  density: DensityMode;
  quickView: QuickView;
  onEdit: (task: PlannerTask) => void;
  onDelete: (task: PlannerTask) => void;
  onRestore: (task: PlannerTask) => void;
  onPermanentDelete: (task: PlannerTask) => void;
  onMove: (task: PlannerTask, direction: -1 | 1) => void;
  onDragStart: (id: string) => void;
  onDrop: (task: PlannerTask) => void;
}) {
  const { task, density, quickView } = props;
  const inTrash = quickView === "回收站";
  return (
    <article
      className={`task-card note-${task.noteColor} priority-${task.priority}`}
      draggable
      onDragStart={() => props.onDragStart(task.id)}
      onDragOver={(event) => event.preventDefault()}
      onDrop={() => props.onDrop(task)}
      onContextMenu={(event) => {
        event.preventDefault();
        if (inTrash) props.onRestore(task);
        else props.onEdit(task);
      }}
      title={inTrash ? "右键恢复" : "右键编辑"}
    >
      <div className="priority-strip" />
      <div className="task-content">
        <div className="task-title-row">
          <GripVertical size={15} />
          <h2>{task.title}</h2>
        </div>
        <time>{task.start} / {task.end}</time>
        <div className="task-tags">
          <span>{task.module}</span>
          <span>{task.owner}</span>
          <span>{task.status}</span>
        </div>
        <p>{task.note || "暂无便签"}</p>
        {density === "default" ? (
          <div className="card-actions">
            {inTrash ? (
              <>
                <button onClick={() => props.onRestore(task)}><ArchiveRestore size={15} />恢复</button>
                <button onClick={() => props.onPermanentDelete(task)}>彻底删除</button>
              </>
            ) : (
              <>
                <button onClick={() => props.onEdit(task)}>编辑</button>
                <button onClick={() => props.onDelete(task)}>删除</button>
                <button aria-label="上移" onClick={() => props.onMove(task, -1)}>↑</button>
                <button aria-label="下移" onClick={() => props.onMove(task, 1)}>↓</button>
              </>
            )}
          </div>
        ) : null}
      </div>
    </article>
  );
}

function TaskDialog(props: { task: PlannerTask; modules: string[]; onCancel: () => void; onSave: (task: PlannerTask) => void }) {
  const [draft, setDraft] = useState(props.task);

  function submit(event: FormEvent) {
    event.preventDefault();
    if (!draft.title.trim()) return;
    props.onSave({ ...draft, title: draft.title.trim(), module: draft.module.trim() || "其他", owner: draft.owner.trim() || "我" });
  }

  return (
    <div className="dialog-backdrop" role="presentation">
      <form className="task-dialog" onSubmit={submit}>
        <header>
          <h2>{props.task.title ? "编辑任务" : "新增任务"}</h2>
          <button type="button" aria-label="关闭" onClick={props.onCancel}><X size={18} /></button>
        </header>
        <label>任务标题<input value={draft.title} onChange={(event) => setDraft({ ...draft, title: event.target.value })} autoFocus /></label>
        <div className="form-grid">
          <label>开始日期<input type="date" value={draft.start} onChange={(event) => setDraft({ ...draft, start: event.target.value })} /></label>
          <label>结束日期<input type="date" value={draft.end} onChange={(event) => setDraft({ ...draft, end: event.target.value })} /></label>
          <label>模块<input list="module-options" value={draft.module} onChange={(event) => setDraft({ ...draft, module: event.target.value })} /></label>
          <label>负责人<input value={draft.owner} onChange={(event) => setDraft({ ...draft, owner: event.target.value })} /></label>
          <label>优先级<select value={draft.priority} onChange={(event) => setDraft({ ...draft, priority: event.target.value as TaskPriority })}>{priorities.map((item) => <option key={item}>{item}</option>)}</select></label>
          <label>状态<select value={draft.status} onChange={(event) => setDraft({ ...draft, status: event.target.value as TaskStatus })}>{statuses.map((item) => <option key={item}>{item}</option>)}</select></label>
        </div>
        <datalist id="module-options">{props.modules.map((module) => <option key={module} value={module} />)}</datalist>
        <div className="color-row">{noteColors.map((color) => <button type="button" key={color} className={`swatch note-${color} ${draft.noteColor === color ? "selected" : ""}`} onClick={() => setDraft({ ...draft, noteColor: color })} />)}</div>
        <label>便签<textarea value={draft.note} onChange={(event) => setDraft({ ...draft, note: event.target.value })} /></label>
        <footer>
          <button type="button" onClick={props.onCancel}>取消</button>
          <button type="submit" className="primary">保存</button>
        </footer>
      </form>
    </div>
  );
}

function EmptyState({ onAdd }: { onAdd: () => void }) {
  return (
    <div className="empty-state">
      <strong>当前视图没有任务</strong>
      <button onClick={onAdd}>新增任务</button>
    </div>
  );
}

function dateToLocalDateString(d: Date): string {
  const year = d.getFullYear();
  const month = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function todayString() {
  return dateToLocalDateString(new Date());
}

function unique(values: string[]) {
  return [...new Set(values.map((value) => value.trim()).filter(Boolean))];
}

function filterQuickView(task: PlannerTask, quickView: QuickView) {
  if (quickView === "回收站") return Boolean(task.deletedAt);
  if (task.deletedAt) return false;
  if (quickView === "已完成") return task.status === "已完成";
  if (quickView === "过往任务") return task.end < todayString() && task.status !== "已完成";
  return task.status !== "已完成";
}

function isTaskInScope(task: PlannerTask, selectedDate: string, mode: ViewMode) {
  if (mode === "全览") return true;
  const start = new Date(`${task.start}T00:00:00`);
  const end = new Date(`${task.end}T23:59:59`);
  const selected = new Date(`${selectedDate}T12:00:00`);
  if (mode === "周") {
    const [weekStart, weekEnd] = weekRange(selected);
    return end >= weekStart && start <= weekEnd;
  }
  if (mode === "月") return start.getFullYear() === selected.getFullYear() && start.getMonth() === selected.getMonth();
  const quarter = Math.floor(selected.getMonth() / 3);
  return start.getFullYear() === selected.getFullYear() && Math.floor(start.getMonth() / 3) === quarter;
}

function makeWeekDays(selectedDate: string) {
  const [start] = weekRange(new Date(`${selectedDate}T12:00:00`));
  return Array.from({ length: 7 }, (_, index) => {
    const date = new Date(start);
    date.setDate(start.getDate() + index);
    return { label: `周${"一二三四五六日"[index]}`, value: dateToLocalDateString(date), day: `${date.getMonth() + 1}/${date.getDate()}` };
  });
}

function weekRange(date: Date): [Date, Date] {
  const start = new Date(date);
  const day = start.getDay() || 7;
  start.setDate(start.getDate() - day + 1);
  start.setHours(0, 0, 0, 0);
  const end = new Date(start);
  end.setDate(start.getDate() + 6);
  end.setHours(23, 59, 59, 999);
  return [start, end];
}

function shiftDate(value: string, mode: ViewMode, direction: -1 | 1) {
  const date = new Date(`${value}T12:00:00`);
  if (mode === "周") date.setDate(date.getDate() + direction * 7);
  else if (mode === "月") date.setMonth(date.getMonth() + direction);
  else if (mode === "季度") date.setMonth(date.getMonth() + direction * 3);
  else date.setFullYear(date.getFullYear() + direction);
  return dateToLocalDateString(date);
}

function formatPeriod(value: string, mode: ViewMode) {
  const date = new Date(`${value}T12:00:00`);
  if (mode === "周") {
    const [start, end] = weekRange(date);
    return `${shortDate(start)} - ${shortDate(end)}`;
  }
  if (mode === "月") return `${date.getFullYear()}-${date.getMonth() + 1}`;
  if (mode === "季度") return `${date.getFullYear()} Q${Math.floor(date.getMonth() / 3) + 1}`;
  return "全部任务";
}

function shortDate(date: Date) {
  return `${String(date.getFullYear()).slice(2)}-${date.getMonth() + 1}-${date.getDate()}`;
}
