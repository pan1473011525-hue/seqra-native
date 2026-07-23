import type { TaskV2 } from "../domain/plannerV2";
import { priorityColor } from "./theme";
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
  chipColor?: string;
  dateText?: string;
  selected?: boolean;
  onClick?: () => void;
  onToggle: () => void;
  onContextMenu?: (x: number, y: number) => void;
}) {
  const done = props.task.status === "已完成";
  const dateText = props.dateText ?? monthDaySlash(props.task.end);
  return (
    <div
      className={`v2-task-row${props.selected ? " selected" : ""}`}
      onClick={props.onClick}
      onContextMenu={event => { if (props.onContextMenu) { event.preventDefault(); event.stopPropagation(); props.onContextMenu(event.clientX, event.clientY); } }}
    >
      <TaskCheckbox task={props.task} onToggle={props.onToggle} />
      <span className={`v2-task-row-title${done ? " done" : ""}`}>{props.task.title}</span>
      {props.chipLabel ? <TagChip label={props.chipLabel} color={props.chipColor} /> : null}
      <span className="v2-task-row-spacer" />
      <span className="v2-task-row-date">{dateText}</span>
      <span className="v2-priority-dot" style={{ background: priorityColor(props.task.priority) }} />
    </div>
  );
}
