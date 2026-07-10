import { useState, useCallback } from "react";
import type { DensityMode, NoteColor, PlannerTask, QuickView, TaskPriority, TaskStatus, TaskSyncStatus } from "../types";
import { ArchiveRestore, CheckCircle2, CloudUpload, Edit3, GripVertical, RefreshCw, Trash2, TriangleAlert } from "lucide-react";

const priorities: TaskPriority[] = ["高", "中", "低"];
const statuses: TaskStatus[] = ["待开始", "规划中", "推进中", "已完成"];
const noteColors: NoteColor[] = ["paper", "sage", "sky", "lavender", "peach", "wheat"];
const noteColorNames: Record<NoteColor, string> = {
  paper: "雾钢蓝", sage: "月雾青", sky: "冷湖蓝", lavender: "薄藤紫", peach: "樱雾粉", wheat: "烛金琥珀",
};

interface TaskCardProps {
  task: PlannerTask;
  density: DensityMode;
  quickView: QuickView;
  onEdit: (task: PlannerTask) => void;
  onUpdate: (task: PlannerTask) => void;
  onDelete: (task: PlannerTask) => void;
  onRestore: (task: PlannerTask) => void;
  onPermanentDelete: (task: PlannerTask) => void;
  onMove: (task: PlannerTask, direction: -1 | 1) => void;
  onDragStart: (id: string) => void;
  onDrop: (task: PlannerTask) => void;
  modules: string[];
  onOpenCanvas: (task: PlannerTask) => void;
}

export function TaskCard(props: TaskCardProps) {
  const { task, density, quickView } = props;
  const inTrash = quickView === "回收站";
  const [noteDraft, setNoteDraft] = useState(task.note);
  const [hover, setHover] = useState(false);
  const moduleOptions = props.modules.includes(task.module) ? props.modules : [...props.modules, task.module];

  // Sync noteDraft when task changes externally
  if (noteDraft !== task.note && document.activeElement?.tagName !== "TEXTAREA") {
    // Only sync if textarea isn't focused
  }

  const handleFieldChange = useCallback(<K extends keyof PlannerTask>(key: K, value: PlannerTask[K]) => {
    props.onUpdate({ ...task, [key]: value });
  }, [props, task]);

  const handleNoteBlur = useCallback(() => {
    const trimmed = noteDraft.trim();
    if (trimmed !== task.note) {
      props.onUpdate({ ...task, note: trimmed });
    }
  }, [props, task, noteDraft]);

  const handleNoteKeyDown = useCallback((e: React.KeyboardEvent) => {
    if (e.key === "Enter" && (e.ctrlKey || e.metaKey)) {
      (e.target as HTMLTextAreaElement).blur();
    }
  }, []);

  const handleCanvasDoubleClick = useCallback((event: React.MouseEvent<HTMLElement>) => {
    const target = event.target as HTMLElement;
    if (target.closest("[data-no-canvas-open],button,input,textarea,select,a,label,h2,time,.task-tags,.card-meta-grid,.card-note,.action-rail,.task-title-row")) {
      return;
    }
    props.onOpenCanvas(task);
  }, [props, task]);

  if (inTrash) {
    return (
      <article
        className="task-card note-paper"
      >
        <div className="priority-strip" />
        <div className="task-content">
          <div className="task-title-row">
            <GripVertical size={13} />
            <h2 data-no-canvas-open>{task.title}</h2>
          </div>
          <time data-no-canvas-open>{task.start} / {task.end}</time>
          <div className="task-tags overview-tags" data-no-canvas-open>
            <span>{task.module}</span><span>{task.owner}</span><span>{task.status}</span>
          </div>
          <div className="card-actions">
            <button data-no-canvas-open onClick={() => props.onRestore(task)}><ArchiveRestore size={13} />恢复</button>
            <button data-no-canvas-open onClick={() => props.onPermanentDelete(task)}>彻底删除</button>
          </div>
        </div>
      </article>
    );
  }

  // ── Overview density: compact ──
  if (density === "overview") {
    return (
      <article
        className={`task-card note-${task.noteColor} priority-${task.priority}`}
        draggable
        onDragStart={() => props.onDragStart(task.id)}
        onDragOver={(e) => e.preventDefault()}
        onDrop={() => props.onDrop(task)}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        onDoubleClick={handleCanvasDoubleClick}
      >
        <div className="priority-strip" />
        <div className="task-content">
          <div className="task-title-row">
            <GripVertical size={12} />
            <h2 data-no-canvas-open>{task.title}</h2>
            <TaskSyncIndicator status={task.syncStatus} />
          </div>
          <time data-no-canvas-open>{task.start} / {task.end}</time>
          <div className="task-tags" data-no-canvas-open>
            <span>{task.module}</span><span>{task.owner}</span><span>{task.status}</span>
          </div>
          {task.note ? <p data-no-canvas-open>{task.note}</p> : null}
          {hover ? (
            <div className="action-rail" data-no-canvas-open>
              <button onClick={() => props.onEdit(task)} title="编辑"><Edit3 size={12} /></button>
              <button onClick={() => props.onDelete(task)} title="删除"><Trash2 size={12} /></button>
            </div>
          ) : null}
        </div>
      </article>
    );
  }

  // ── Default density: full structure ──
  return (
    <article
      className={`task-card note-${task.noteColor} priority-${task.priority}`}
      draggable
      onDragStart={() => props.onDragStart(task.id)}
      onDragOver={(e) => e.preventDefault()}
      onDrop={() => props.onDrop(task)}
    onMouseEnter={() => setHover(true)}
    onMouseLeave={() => setHover(false)}
      onDoubleClick={handleCanvasDoubleClick}
    >
      <div className="priority-strip" />
      <div className="task-content">
        {/* Header */}
        <header className="card-header">
          <div className="task-title-row">
            <GripVertical size={13} />
            <h2 data-no-canvas-open>{task.title}</h2>
            <TaskSyncIndicator status={task.syncStatus} />
          </div>
          <time data-no-canvas-open>{task.start} / {task.end}</time>
        </header>

        {/* Meta grid 2×2 */}
        <div className="card-meta-grid" data-no-canvas-open>
          <Field label="模块">
            <select value={task.module} onChange={(e) => handleFieldChange("module", e.target.value)}>
              {moduleOptions.map((module) => <option key={module} value={module}>{module}</option>)}
            </select>
          </Field>
          <Field label="负责人">
            <input value={task.owner} onChange={(e) => handleFieldChange("owner", e.target.value)} placeholder="我" />
          </Field>
          <Field label="状态">
            <select value={task.status} onChange={(e) => handleFieldChange("status", e.target.value as TaskStatus)}>
              {statuses.map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
          </Field>
          <Field label="颜色">
            <select value={task.noteColor} onChange={(e) => handleFieldChange("noteColor", e.target.value as NoteColor)}>
              {noteColors.map((c) => <option key={c} value={c}>{noteColorNames[c]}</option>)}
            </select>
          </Field>
        </div>

        {/* Note area */}
        <div className="card-note" data-no-canvas-open>
          <label>便签</label>
          <textarea
            value={noteDraft}
            onChange={(e) => setNoteDraft(e.target.value)}
            onBlur={handleNoteBlur}
            onKeyDown={handleNoteKeyDown}
            placeholder="暂无便签"
            rows={2}
          />
        </div>

        {/* Hover action rail */}
        {hover ? (
          <div className="action-rail" data-no-canvas-open>
            <button onClick={() => props.onEdit(task)} title="编辑"><Edit3 size={13} /></button>
            <button onClick={() => props.onDelete(task)} title="删除"><Trash2 size={13} /></button>
          </div>
        ) : null}
      </div>
    </article>
  );
}

/** Small labeled field wrapper */
function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="card-field">
      <span className="card-field-label">{label}</span>
      <div className="card-field-value">{children}</div>
    </div>
  );
}

function TaskSyncIndicator({ status }: { status?: TaskSyncStatus | null }) {
  const resolved = status ?? "synced";
  const detail: Record<TaskSyncStatus, { label: string; icon: typeof CheckCircle2 }> = {
    synced: { label: "已同步", icon: CheckCircle2 },
    pending_create: { label: "待同步：新建任务", icon: CloudUpload },
    pending_update: { label: "待同步：本地修改", icon: CloudUpload },
    pending_delete: { label: "待同步：删除任务", icon: CloudUpload },
    syncing: { label: "同步中", icon: RefreshCw },
    failed: { label: "同步失败，已保留本地修改", icon: TriangleAlert },
    conflict: { label: "发现数据冲突", icon: TriangleAlert },
  };
  const current = detail[resolved];
  const Icon = current.icon;
  return (
    <span className={`task-sync-indicator ${resolved}`} title={current.label} aria-label={current.label} data-no-canvas-open>
      <Icon size={13} />
    </span>
  );
}
