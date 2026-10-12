import { Folder } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { noteColors, priorityColor } from "./theme";
import { monthDaySlash } from "./dates";
import { TagChip } from "./ui";

export function TaskCheckbox(props: { task: TaskV2; size?: number; onToggle: () => void }) {
  const done = props.task.status === "已完成";
  const size = props.size ?? 16;
  return (
    <button
      type="button"
      className={`v2-checkbox${done ? " done" : ""}`}
      style={{ width: size, height: size, borderColor: done ? "var(--accent)" : priorityColor(props.task.priority) }}
      onClick={event => { event.stopPropagation(); props.onToggle(); }}
      aria-label={done ? "标记为未完成" : "标记为已完成"}
    >
      {done ? <svg viewBox="0 0 10 8" width={size * 0.55} height={size * 0.45}><path d="M1 4l2.6 2.6L9 1" fill="none" stroke="#fff" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" /></svg> : null}
    </button>
  );
}

export function TaskRow(props: {
  task: TaskV2;
  chipLabel?: string;
  relationLabel?: string;
  chipColor?: string;
  dateText?: string;
  selected?: boolean;
  onClick?: () => void;
  onToggle: () => void;
  onContextMenu?: (x: number, y: number) => void;
}) {
  const done = props.task.status === "已完成";
  const dateText = props.dateText ?? monthDaySlash(props.task.end);
  // macOS SeqraComponents.swift TaskCardColorSurface：任务行背景叠加 noteColor soft 约 20% 色层，
  // 左侧用 strong 色做边缘强调条；选中态仍走 v2.css 的 .selected 样式。
  const note = noteColors[props.task.noteColor] ?? { soft: "#EDF5FA", strong: "#8FA1B5" };
  return (
    <div
      className={`v2-task-row${props.relationLabel !== undefined ? " v2-task-row-with-relation" : ""}${props.selected ? " selected" : ""}`}
      style={{
        position: "relative",
        background: props.selected ? undefined : `color-mix(in srgb, ${note.soft} 20%, transparent)`,
      }}
      tabIndex={0} role="button" data-task-id={props.task.id} aria-label={`查看任务：${props.task.title}`}
      onKeyDown={event => {
        if (event.target !== event.currentTarget) return;
        if (event.key === "Enter" || event.key === " ") { event.preventDefault(); props.onClick?.(); }
        else if (props.onContextMenu && (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10"))) {
          event.preventDefault(); const rect = event.currentTarget.getBoundingClientRect(); props.onContextMenu(rect.x, rect.bottom);
        }
      }}
      onClick={event => { event.currentTarget.focus(); props.onClick?.(); }}
      onContextMenu={event => { if (props.onContextMenu) { event.preventDefault(); event.stopPropagation(); props.onContextMenu(event.clientX, event.clientY); } }}
    >
      <span style={{ position: "absolute", left: 3, top: 7, bottom: 7, width: 3, borderRadius: 2, background: note.strong, pointerEvents: "none" }} />
      <TaskCheckbox task={props.task} onToggle={props.onToggle} />
      <span className={`v2-task-row-title${done ? " done" : ""}`}>{props.task.title}</span>
      {props.relationLabel !== undefined ? <span className="v2-task-row-relation"><Folder size={15} /><span>{props.relationLabel || "暂不分类"}</span></span> : null}
      {props.relationLabel === undefined && props.chipLabel ? <TagChip label={props.chipLabel} color={props.chipColor} /> : null}
      <span className="v2-task-row-spacer" />
      <span className="v2-task-row-date">{dateText}</span>
      <span className="v2-priority-dot" style={{ background: priorityColor(props.task.priority) }} />
    </div>
  );
}
