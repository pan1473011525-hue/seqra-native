import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronLeft, Plus, X } from "lucide-react";
import type { CanvasItem, PlannerTask } from "../types";

interface TaskCanvasProps {
  ownerTask: PlannerTask;
  tasks: PlannerTask[];
  items: CanvasItem[];
  onAddTask: (taskId: string) => Promise<void>;
  onUpdateItem: (item: CanvasItem) => Promise<void>;
  onRemoveItem: (id: string) => Promise<void>;
  onBack: () => void;
}

type DragState = {
  id: string;
  pointerId: number;
  startX: number;
  startY: number;
  itemX: number;
  itemY: number;
};

export function TaskCanvas({ ownerTask, tasks, items, onAddTask, onUpdateItem, onRemoveItem, onBack }: TaskCanvasProps) {
  const [addOpen, setAddOpen] = useState(false);
  const [pendingId, setPendingId] = useState<string | null>(null);
  const [draftPositions, setDraftPositions] = useState<Record<string, { x: number; y: number }>>({});
  const dragRef = useRef<DragState | null>(null);
  const taskById = useMemo(() => new Map(tasks.map((task) => [task.id, task])), [tasks]);
  const activeItems = useMemo(
    () => items
      .filter((item) => item.ownerTaskId === ownerTask.id && !item.deletedAt && taskById.has(item.taskId))
      .sort((a, b) => a.zIndex - b.zIndex || a.createdAt.localeCompare(b.createdAt)),
    [items, ownerTask.id, taskById],
  );
  const placedTaskIds = useMemo(() => new Set(activeItems.map((item) => item.taskId)), [activeItems]);
  const availableTasks = useMemo(
    () => tasks.filter((task) => !task.deletedAt && task.id !== ownerTask.id && !placedTaskIds.has(task.id)),
    [ownerTask.id, tasks, placedTaskIds],
  );

  useEffect(() => {
    function handlePointerMove(event: PointerEvent) {
      const dragging = dragRef.current;
      if (!dragging || event.pointerId !== dragging.pointerId) return;
      const nextX = Math.max(12, dragging.itemX + event.clientX - dragging.startX);
      const nextY = Math.max(12, dragging.itemY + event.clientY - dragging.startY);
      setDraftPositions((current) => ({ ...current, [dragging.id]: { x: nextX, y: nextY } }));
    }

    async function handlePointerUp(event: PointerEvent) {
      const dragging = dragRef.current;
      if (!dragging || event.pointerId !== dragging.pointerId) return;
      dragRef.current = null;
      const item = activeItems.find((candidate) => candidate.id === dragging.id);
      const draft = item ? draftPositions[item.id] : undefined;
      if (item && draft && (draft.x !== item.x || draft.y !== item.y)) {
        await onUpdateItem({ ...item, x: draft.x, y: draft.y });
      }
      setDraftPositions((current) => {
        const next = { ...current };
        delete next[dragging.id];
        return next;
      });
    }

    window.addEventListener("pointermove", handlePointerMove);
    window.addEventListener("pointerup", handlePointerUp);
    window.addEventListener("pointercancel", handlePointerUp);
    return () => {
      window.removeEventListener("pointermove", handlePointerMove);
      window.removeEventListener("pointerup", handlePointerUp);
      window.removeEventListener("pointercancel", handlePointerUp);
    };
  }, [activeItems, draftPositions, onUpdateItem]);

  async function addTask(taskId: string) {
    setPendingId(taskId);
    try {
      await onAddTask(taskId);
      setAddOpen(false);
    } finally {
      setPendingId(null);
    }
  }

  return (
    <section className="task-canvas" aria-label="任务画布">
      <div className="task-canvas-toolbar">
        <div>
          <button className="task-canvas-back" onClick={onBack}><ChevronLeft size={15} />返回排期</button>
          <span>当前任务</span>
          <strong>{ownerTask.title}</strong>
          <small>{activeItems.length} 项画布任务</small>
        </div>
        <button onClick={() => setAddOpen(true)}><Plus size={15} />添加任务</button>
      </div>

      <div className="task-canvas-board">
        {activeItems.length === 0 ? (
          <div className="task-canvas-empty">
            <strong>还没有画布任务</strong>
            <span>从未删除任务中添加卡片后，可以拖拽整理位置。</span>
            <button onClick={() => setAddOpen(true)}><Plus size={15} />添加任务</button>
          </div>
        ) : null}
        {activeItems.map((item) => {
          const task = taskById.get(item.taskId);
          if (!task) return null;
          const draft = draftPositions[item.id];
          const x = draft?.x ?? item.x;
          const y = draft?.y ?? item.y;
          return (
            <article
              key={item.id}
              className={`canvas-task-card note-${task.noteColor}`}
              style={{
                left: x,
                top: y,
                width: item.width,
                minHeight: item.height,
                zIndex: item.zIndex,
                transform: `rotate(${item.rotation}deg)`,
              }}
              onPointerDown={(event) => {
                if ((event.target as HTMLElement).closest("button")) return;
                event.currentTarget.setPointerCapture(event.pointerId);
                dragRef.current = {
                  id: item.id,
                  pointerId: event.pointerId,
                  startX: event.clientX,
                  startY: event.clientY,
                  itemX: x,
                  itemY: y,
                };
              }}
            >
              <header>
                <span>{task.module}</span>
                <button onClick={() => onRemoveItem(item.id)} title="移出画布" aria-label="移出画布"><X size={14} /></button>
              </header>
              <strong>{task.title}</strong>
              <div className="canvas-task-meta">
                <span>{task.owner}</span>
                <span>{task.status}</span>
                <span>{task.start} / {task.end}</span>
              </div>
              {task.note ? <p>{task.note}</p> : null}
            </article>
          );
        })}
      </div>

      {addOpen ? (
        <div className="canvas-add-backdrop" onClick={() => setAddOpen(false)}>
          <div className="canvas-add-panel" onClick={(event) => event.stopPropagation()}>
            <header>
              <h2>添加到任务画布</h2>
              <button onClick={() => setAddOpen(false)} aria-label="关闭"><X size={16} /></button>
            </header>
            <div className="canvas-add-list">
              {availableTasks.length === 0 ? <p className="canvas-add-empty">可添加的未删除任务都已在当前任务画布中。</p> : null}
              {availableTasks.map((task) => (
                <button key={task.id} onClick={() => addTask(task.id)} disabled={pendingId === task.id}>
                  <strong>{task.title}</strong>
                  <span>{task.module} · {task.owner} · {task.status}</span>
                </button>
              ))}
            </div>
          </div>
        </div>
      ) : null}
    </section>
  );
}
