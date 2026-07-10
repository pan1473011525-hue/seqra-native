import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { convertFileSrc } from "@tauri-apps/api/core";
import {
  AlignCenter,
  AlignLeft,
  AlignRight,
  ArrowDownToLine,
  ArrowUpToLine,
  Bold,
  ChevronLeft,
  ImagePlus,
  Italic,
  Plus,
  Trash2,
  Type,
} from "lucide-react";
import type { PlannerTask, TaskCanvasItem } from "../types";

interface TaskCanvasProps {
  ownerTask: PlannerTask;
  items: TaskCanvasItem[];
  onAddText: () => Promise<void>;
  onAddImage: () => Promise<void>;
  onImportImage: (sourcePath: string, x?: number, y?: number) => Promise<void>;
  onUpdateItem: (item: TaskCanvasItem) => Promise<void>;
  onRemoveItem: (id: string) => Promise<void>;
  onBack: () => void;
}

type ItemLayout = Pick<TaskCanvasItem, "x" | "y" | "width" | "height">;
type ResizeCorner = "top-left" | "top-right" | "bottom-left" | "bottom-right";
type PointerAction =
  | { kind: "drag"; id: string; pointerId: number; startX: number; startY: number; itemX: number; itemY: number }
  | { kind: "resize"; id: string; pointerId: number; corner: ResizeCorner; startX: number; startY: number; layout: ItemLayout };

const supportedImagePattern = /\.(png|jpe?g|webp)$/i;
const minImageWidth = 140;
const minImageHeight = 100;

export function TaskCanvas({ ownerTask, items, onAddText, onAddImage, onImportImage, onUpdateItem, onRemoveItem, onBack }: TaskCanvasProps) {
  const boardRef = useRef<HTMLDivElement | null>(null);
  const pointerActionRef = useRef<PointerAction | null>(null);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [draftText, setDraftText] = useState<Record<string, string>>({});
  const [draftLayouts, setDraftLayouts] = useState<Record<string, ItemLayout>>({});
  const [isDragOver, setIsDragOver] = useState(false);
  const [contextMenu, setContextMenu] = useState<{ id: string; x: number; y: number } | null>(null);

  const activeItems = useMemo(
    () => items
      .filter((item) => item.taskId === ownerTask.id && !item.deletedAt)
      .sort((left, right) => left.zIndex - right.zIndex || left.createdAt.localeCompare(right.createdAt)),
    [items, ownerTask.id],
  );
  const selectedItem = activeItems.find((item) => item.id === selectedId) ?? null;

  const itemLayout = useCallback((item: TaskCanvasItem): ItemLayout => draftLayouts[item.id] ?? {
    x: item.x,
    y: item.y,
    width: item.width,
    height: item.height,
  }, [draftLayouts]);

  const clearSelection = useCallback(() => {
    setSelectedId(null);
    setContextMenu(null);
  }, []);

  const saveText = useCallback(async (item: TaskCanvasItem) => {
    const nextText = (draftText[item.id] ?? item.textContent ?? "").trim() || "双击编辑文字";
    setEditingId(null);
    if (nextText !== (item.textContent ?? "")) {
      await onUpdateItem({ ...item, textContent: nextText });
    }
  }, [draftText, onUpdateItem]);

  useEffect(() => {
    const handleKeyDown = (event: KeyboardEvent) => {
      const target = event.target as HTMLElement | null;
      if (target?.closest("input, textarea, select")) return;
      if (event.key === "Escape") {
        event.preventDefault();
        if (editingId && selectedItem) void saveText(selectedItem);
        else clearSelection();
      }
      if ((event.key === "Delete" || event.key === "Backspace") && selectedId && !editingId) {
        event.preventDefault();
        void onRemoveItem(selectedId);
        clearSelection();
      }
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [clearSelection, editingId, onRemoveItem, saveText, selectedId, selectedItem]);

  const importDroppedPaths = useCallback(async (paths: string[], x: number, y: number) => {
    const supportedPaths = paths.filter((path) => supportedImagePattern.test(path));
    for (const [index, path] of supportedPaths.entries()) {
      await onImportImage(path, Math.max(12, x + index * 18), Math.max(12, y + index * 18));
    }
  }, [onImportImage]);

  useEffect(() => {
    if (!("__TAURI_INTERNALS__" in window)) return;
    let disposed = false;
    let unlisten: (() => void) | undefined;

    void import("@tauri-apps/api/webview").then(async ({ getCurrentWebview }) => {
      const stop = await getCurrentWebview().onDragDropEvent((event) => {
        const board = boardRef.current;
        if (!board || event.payload.type === "leave") {
          setIsDragOver(false);
          return;
        }
        const rect = board.getBoundingClientRect();
        const x = event.payload.position.x / window.devicePixelRatio - rect.left;
        const y = event.payload.position.y / window.devicePixelRatio - rect.top;
        const isOverBoard = x >= 0 && y >= 0 && x <= rect.width && y <= rect.height;
        setIsDragOver(isOverBoard && event.payload.type !== "drop");
        if (event.payload.type === "drop" && isOverBoard) {
          setIsDragOver(false);
          void importDroppedPaths(event.payload.paths, x, y);
        }
      });
      if (disposed) stop();
      else unlisten = stop;
    }).catch(() => undefined);

    return () => {
      disposed = true;
      unlisten?.();
    };
  }, [importDroppedPaths]);

  function startDrag(event: React.PointerEvent<HTMLElement>, item: TaskCanvasItem) {
    const target = event.target as HTMLElement;
    if (target.closest("button, textarea, input, select, .canvas-resize-handle")) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    setSelectedId(item.id);
    setContextMenu(null);
    const layout = itemLayout(item);
    pointerActionRef.current = {
      kind: "drag",
      id: item.id,
      pointerId: event.pointerId,
      startX: event.clientX,
      startY: event.clientY,
      itemX: layout.x,
      itemY: layout.y,
    };
  }

  function startResize(event: React.PointerEvent<HTMLButtonElement>, item: TaskCanvasItem, corner: ResizeCorner) {
    event.preventDefault();
    event.stopPropagation();
    event.currentTarget.setPointerCapture(event.pointerId);
    setSelectedId(item.id);
    pointerActionRef.current = {
      kind: "resize",
      id: item.id,
      pointerId: event.pointerId,
      corner,
      startX: event.clientX,
      startY: event.clientY,
      layout: itemLayout(item),
    };
  }

  function movePointer(event: React.PointerEvent<HTMLDivElement>) {
    const action = pointerActionRef.current;
    if (!action || event.pointerId !== action.pointerId) return;
    if (action.kind === "drag") {
      setDraftLayouts((current) => ({
        ...current,
        [action.id]: {
          ...(current[action.id] ?? findItemLayout(activeItems, action.id)),
          x: Math.max(12, action.itemX + event.clientX - action.startX),
          y: Math.max(12, action.itemY + event.clientY - action.startY),
        },
      }));
      return;
    }

    const item = activeItems.find((candidate) => candidate.id === action.id);
    if (!item) return;
    const next = resizedImageLayout(
      action.layout,
      action.corner,
      event.clientX - action.startX,
      event.clientY - action.startY,
    );
    setDraftLayouts((current) => ({ ...current, [item.id]: next }));
  }

  async function endPointer(event: React.PointerEvent<HTMLDivElement>) {
    const action = pointerActionRef.current;
    if (!action || event.pointerId !== action.pointerId) return;
    pointerActionRef.current = null;
    const item = activeItems.find((candidate) => candidate.id === action.id);
    const layout = item ? draftLayouts[item.id] : undefined;
    if (item && layout && hasLayoutChanged(item, layout)) {
      await onUpdateItem({ ...item, ...layout });
    }
    setDraftLayouts((current) => {
      const next = { ...current };
      delete next[action.id];
      return next;
    });
  }

  async function updateSelectedText(patch: Partial<Pick<TaskCanvasItem, "textFontSize" | "textColor" | "textBold" | "textItalic" | "textAlignment">>) {
    if (!selectedItem || selectedItem.itemType !== "text") return;
    await onUpdateItem({ ...selectedItem, ...patch });
  }

  async function moveSelectedLayer(direction: "front" | "back") {
    if (!selectedItem) return;
    const allZ = activeItems.map((item) => item.zIndex);
    const zIndex = direction === "front" ? Math.max(0, ...allZ) + 1 : Math.min(0, ...allZ) - 1;
    await onUpdateItem({ ...selectedItem, zIndex });
  }

  function startTextEditing(item: TaskCanvasItem) {
    if (item.itemType !== "text") return;
    setSelectedId(item.id);
    setDraftText((current) => ({ ...current, [item.id]: item.textContent ?? "" }));
    setEditingId(item.id);
  }

  return (
    <section className="task-canvas" aria-label="任务画布">
      <div className="task-canvas-toolbar">
        <div className="task-canvas-title-group">
          <button className="task-canvas-back subpage-back" onClick={onBack}><ChevronLeft size={16} />返回</button>
          <h1>任务画布</h1>
          <span className="task-canvas-task-name">{ownerTask.title}</span>
          <small>{activeItems.length} 项画布内容</small>
        </div>
        <div className="task-canvas-actions">
          <button onClick={onAddText}><Plus size={14} />添加文字</button>
          <button onClick={onAddImage}><ImagePlus size={14} />添加图片</button>
          {selectedItem ? (
            <span className="canvas-item-kind"><Type size={13} />{selectedItem.itemType === "text" ? "文字" : "图片"}</span>
          ) : null}
          {selectedItem?.itemType === "text" ? (
            <div className="canvas-text-controls" aria-label="文字样式">
              <button title="减小字号" aria-label="减小字号" onClick={() => void updateSelectedText({ textFontSize: Math.max(10, selectedItem.textFontSize - 2) })}>A-</button>
              <span>{Math.round(selectedItem.textFontSize)}</span>
              <button title="增大字号" aria-label="增大字号" onClick={() => void updateSelectedText({ textFontSize: Math.min(72, selectedItem.textFontSize + 2) })}>A+</button>
              <button className={selectedItem.textBold ? "active" : ""} title="粗体" aria-label="粗体" onClick={() => void updateSelectedText({ textBold: !selectedItem.textBold })}><Bold size={14} /></button>
              <button className={selectedItem.textItalic ? "active" : ""} title="斜体" aria-label="斜体" onClick={() => void updateSelectedText({ textItalic: !selectedItem.textItalic })}><Italic size={14} /></button>
              <input aria-label="文字颜色" type="color" value={selectedItem.textColor} onChange={(event) => void updateSelectedText({ textColor: event.target.value })} />
              <button className={selectedItem.textAlignment === "left" ? "active" : ""} title="左对齐" aria-label="左对齐" onClick={() => void updateSelectedText({ textAlignment: "left" })}><AlignLeft size={14} /></button>
              <button className={selectedItem.textAlignment === "center" ? "active" : ""} title="居中对齐" aria-label="居中对齐" onClick={() => void updateSelectedText({ textAlignment: "center" })}><AlignCenter size={14} /></button>
              <button className={selectedItem.textAlignment === "right" ? "active" : ""} title="右对齐" aria-label="右对齐" onClick={() => void updateSelectedText({ textAlignment: "right" })}><AlignRight size={14} /></button>
            </div>
          ) : null}
          {selectedItem ? (
            <div className="canvas-layer-controls" aria-label="图层顺序">
              <button title="置于顶层" aria-label="置于顶层" onClick={() => void moveSelectedLayer("front")}><ArrowUpToLine size={15} /></button>
              <button title="置于底层" aria-label="置于底层" onClick={() => void moveSelectedLayer("back")}><ArrowDownToLine size={15} /></button>
            </div>
          ) : null}
        </div>
      </div>

      <div
        ref={boardRef}
        className={`task-canvas-board ${isDragOver ? "is-drag-over" : ""}`}
        onPointerDown={(event) => {
          if (event.target === event.currentTarget) clearSelection();
        }}
        onPointerMove={movePointer}
        onPointerUp={(event) => void endPointer(event)}
        onPointerCancel={(event) => void endPointer(event)}
        onDragEnter={(event) => { event.preventDefault(); setIsDragOver(true); }}
        onDragOver={(event) => event.preventDefault()}
        onDragLeave={(event) => {
          if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setIsDragOver(false);
        }}
        onDrop={(event) => {
          event.preventDefault();
          setIsDragOver(false);
          const rect = event.currentTarget.getBoundingClientRect();
          const paths = Array.from(event.dataTransfer.files)
            .map((file) => (file as File & { path?: string }).path)
            .filter((path): path is string => Boolean(path));
          if (paths.length > 0) void importDroppedPaths(paths, event.clientX - rect.left, event.clientY - rect.top);
        }}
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
          const layout = itemLayout(item);
          const isSelected = selectedId === item.id;
          const style = {
            left: layout.x,
            top: layout.y,
            width: layout.width,
            height: layout.height,
            zIndex: item.zIndex,
            transform: `rotate(${item.rotation}deg)`,
          };
          return (
            <article
              key={item.id}
              className={`canvas-item canvas-${item.itemType}-item ${isSelected ? "is-selected" : ""}`}
              style={style}
              onPointerDown={(event) => startDrag(event, item)}
              onContextMenu={(event) => {
                event.preventDefault();
                setSelectedId(item.id);
                setContextMenu({ id: item.id, x: event.clientX, y: event.clientY });
              }}
              onDoubleClick={() => startTextEditing(item)}
            >
              {isSelected ? <span className="canvas-item-type">{item.itemType === "text" ? "文字" : "图片"}</span> : null}
              <button className="canvas-item-delete" onClick={() => { void onRemoveItem(item.id); clearSelection(); }} title="删除" aria-label="删除"><Trash2 size={13} /></button>
              {item.itemType === "image" ? (
                <div className="canvas-image-content">
                  {item.imagePath ? <img src={toAssetSrc(item.imagePath)} alt="画布图片" draggable={false} /> : <div className="canvas-image-missing">图片路径缺失</div>}
                </div>
              ) : editingId === item.id ? (
                <textarea
                  value={draftText[item.id] ?? item.textContent ?? ""}
                  autoFocus
                  onChange={(event) => setDraftText((current) => ({ ...current, [item.id]: event.target.value }))}
                  onBlur={() => void saveText(item)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) event.currentTarget.blur();
                  }}
                  style={textStyle(item)}
                />
              ) : (
                <p style={textStyle(item)}>{item.textContent || "双击编辑文字"}</p>
              )}
              {isSelected && item.itemType === "image" ? (
                (["top-left", "top-right", "bottom-left", "bottom-right"] as ResizeCorner[]).map((corner) => (
                  <button
                    key={corner}
                    className={`canvas-resize-handle ${corner}`}
                    aria-label="缩放图片"
                    onPointerDown={(event) => startResize(event, item, corner)}
                  />
                ))
              ) : null}
            </article>
          );
        })}

        {contextMenu ? (
          <div className="canvas-context-menu" style={{ left: contextMenu.x, top: contextMenu.y }} role="menu">
            <button role="menuitem" onClick={() => { void onRemoveItem(contextMenu.id); clearSelection(); }}>删除</button>
          </div>
        ) : null}
      </div>
    </section>
  );
}

function resizedImageLayout(start: ItemLayout, corner: ResizeCorner, deltaX: number, deltaY: number): ItemLayout {
  const fromLeft = corner.includes("left");
  const fromTop = corner.includes("top");
  const horizontalDelta = fromLeft ? -deltaX : deltaX;
  const verticalDelta = fromTop ? -deltaY : deltaY;
  const useVertical = Math.abs(verticalDelta / start.height) > Math.abs(horizontalDelta / start.width);
  const ratio = start.width / start.height;
  const width = useVertical
    ? Math.max(minImageWidth, (start.height + verticalDelta) * ratio)
    : Math.max(minImageWidth, start.width + horizontalDelta);
  const height = Math.max(minImageHeight, width / ratio);
  return {
    width,
    height,
    x: fromLeft ? start.x + start.width - width : start.x,
    y: fromTop ? start.y + start.height - height : start.y,
  };
}

function findItemLayout(items: TaskCanvasItem[], id: string): ItemLayout {
  const item = items.find((candidate) => candidate.id === id);
  return item ? { x: item.x, y: item.y, width: item.width, height: item.height } : { x: 12, y: 12, width: minImageWidth, height: minImageHeight };
}

function hasLayoutChanged(item: TaskCanvasItem, layout: ItemLayout): boolean {
  return item.x !== layout.x || item.y !== layout.y || item.width !== layout.width || item.height !== layout.height;
}

function textStyle(item: TaskCanvasItem) {
  return {
    fontSize: item.textFontSize,
    color: item.textColor,
    fontWeight: item.textBold ? 800 : 650,
    fontStyle: item.textItalic ? "italic" : "normal",
    textAlign: item.textAlignment,
  } as const;
}

function toAssetSrc(path: string): string {
  try {
    return convertFileSrc(path);
  } catch {
    return path;
  }
}
