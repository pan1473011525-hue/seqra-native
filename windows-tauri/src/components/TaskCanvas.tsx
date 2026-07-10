import { useCallback, useMemo, useRef, useState } from "react";
import { convertFileSrc } from "@tauri-apps/api/core";
import { ChevronLeft, ImagePlus, Plus, Trash2 } from "lucide-react";
import type { PlannerTask, TaskCanvasItem } from "../types";

interface TaskCanvasProps {
  ownerTask: PlannerTask;
  items: TaskCanvasItem[];
  onAddText: () => Promise<void>;
  onAddImage: () => Promise<void>;
  onUpdateItem: (item: TaskCanvasItem) => Promise<void>;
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

export function TaskCanvas({ ownerTask, items, onAddText, onAddImage, onUpdateItem, onRemoveItem, onBack }: TaskCanvasProps) {
  const [editingId, setEditingId] = useState<string | null>(null);
  const [draftText, setDraftText] = useState<Record<string, string>>({});
  const [draftPositions, setDraftPositions] = useState<Record<string, { x: number; y: number }>>({});
  const dragRef = useRef<DragState | null>(null);

  const activeItems = useMemo(
    () => items
      .filter((item) => item.taskId === ownerTask.id && !item.deletedAt)
      .sort((left, right) => left.zIndex - right.zIndex || left.createdAt.localeCompare(right.createdAt)),
    [items, ownerTask.id],
  );

  const startDrag = useCallback((event: React.PointerEvent<HTMLElement>, item: TaskCanvasItem) => {
    const target = event.target as HTMLElement;
    if (target.closest("button, textarea, input, select, a")) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    const draft = draftPositions[item.id];
    dragRef.current = {
      id: item.id,
      pointerId: event.pointerId,
      startX: event.clientX,
      startY: event.clientY,
      itemX: draft?.x ?? item.x,
      itemY: draft?.y ?? item.y,
    };
  }, [draftPositions]);

  const moveDrag = useCallback((event: React.PointerEvent<HTMLElement>) => {
    const dragging = dragRef.current;
    if (!dragging || event.pointerId !== dragging.pointerId) return;
    const nextX = Math.max(12, dragging.itemX + event.clientX - dragging.startX);
    const nextY = Math.max(12, dragging.itemY + event.clientY - dragging.startY);
    setDraftPositions((current) => ({ ...current, [dragging.id]: { x: nextX, y: nextY } }));
  }, []);

  const endDrag = useCallback(async (event: React.PointerEvent<HTMLElement>) => {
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
  }, [activeItems, draftPositions, onUpdateItem]);

  async function saveText(item: TaskCanvasItem) {
    const nextText = (draftText[item.id] ?? item.textContent ?? "").trim();
    setEditingId(null);
    if (nextText !== (item.textContent ?? "")) {
      await onUpdateItem({ ...item, textContent: nextText });
    }
  }

  return (
    <section className="task-canvas" aria-label="任务画布">
      <div className="task-canvas-toolbar">
        <div>
          <button className="task-canvas-back" onClick={onBack}><ChevronLeft size={15} />返回排期</button>
          <span>任务画布</span>
          <strong>{ownerTask.title}</strong>
          <small>{activeItems.length} 项画布内容</small>
        </div>
        <div className="task-canvas-actions">
          <button onClick={onAddText}><Plus size={14} />添加文字</button>
          <button onClick={onAddImage}><ImagePlus size={14} />添加图片</button>
        </div>
      </div>

      <div
        className="task-canvas-board"
        onPointerMove={moveDrag}
        onPointerUp={endDrag}
        onPointerCancel={endDrag}
      >
        {activeItems.length === 0 ? (
          <div className="task-canvas-empty">
            <strong>画布还没有内容</strong>
            <span>添加文字或图片，记录想法和素材。</span>
            <div>
              <button onClick={onAddText}><Plus size={14} />添加文字</button>
              <button onClick={onAddImage}><ImagePlus size={14} />添加图片</button>
            </div>
          </div>
        ) : null}

        {activeItems.map((item) => {
          const draft = draftPositions[item.id];
          const x = draft?.x ?? item.x;
          const y = draft?.y ?? item.y;
          const style = {
            left: x,
            top: y,
            width: item.width,
            minHeight: item.height,
            zIndex: item.zIndex,
            transform: `rotate(${item.rotation}deg)`,
          };

          if (item.itemType === "image") {
            return (
              <article
                key={item.id}
                className="canvas-item canvas-image-item"
                style={style}
                onPointerDown={(event) => startDrag(event, item)}
              >
                <button className="canvas-item-delete" onClick={() => onRemoveItem(item.id)} title="删除" aria-label="删除"><Trash2 size={13} /></button>
                {item.imagePath ? (
                  <img src={toAssetSrc(item.imagePath)} alt="画布图片" draggable={false} />
                ) : (
                  <div className="canvas-image-missing">图片路径缺失</div>
                )}
              </article>
            );
          }

          const text = draftText[item.id] ?? item.textContent ?? "";
          return (
            <article
              key={item.id}
              className="canvas-item canvas-text-item"
              style={style}
              onPointerDown={(event) => startDrag(event, item)}
              onDoubleClick={() => {
                setDraftText((current) => ({ ...current, [item.id]: item.textContent ?? "" }));
                setEditingId(item.id);
              }}
            >
              <button className="canvas-item-delete" onClick={() => onRemoveItem(item.id)} title="删除" aria-label="删除"><Trash2 size={13} /></button>
              {editingId === item.id ? (
                <textarea
                  value={text}
                  autoFocus
                  onChange={(event) => setDraftText((current) => ({ ...current, [item.id]: event.target.value }))}
                  onBlur={() => saveText(item)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) {
                      event.currentTarget.blur();
                    }
                  }}
                  style={{
                    fontSize: item.textFontSize,
                    color: item.textColor,
                    fontWeight: item.textBold ? 800 : 650,
                    fontStyle: item.textItalic ? "italic" : "normal",
                    textAlign: item.textAlignment,
                  }}
                />
              ) : (
                <p
                  style={{
                    fontSize: item.textFontSize,
                    color: item.textColor,
                    fontWeight: item.textBold ? 800 : 650,
                    fontStyle: item.textItalic ? "italic" : "normal",
                    textAlign: item.textAlignment,
                  }}
                >
                  {item.textContent || "双击编辑文字"}
                </p>
              )}
            </article>
          );
        })}
      </div>
    </section>
  );
}

function toAssetSrc(path: string): string {
  try {
    return convertFileSrc(path);
  } catch {
    return path;
  }
}
