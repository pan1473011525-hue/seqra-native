import { ChevronLeft } from "lucide-react";
import type { PlannerTask, TaskCanvasItem } from "../types";

interface TaskCanvasProps {
  ownerTask: PlannerTask;
  items: TaskCanvasItem[];
  onUpdateItem: (item: TaskCanvasItem) => Promise<void>;
  onRemoveItem: (id: string) => Promise<void>;
  onBack: () => void;
}

export function TaskCanvas({ ownerTask, items, onBack }: TaskCanvasProps) {
  const activeItems = items
    .filter((item) => item.taskId === ownerTask.id && !item.deletedAt)
    .sort((left, right) => left.zIndex - right.zIndex || left.createdAt.localeCompare(right.createdAt));

  return (
    <section className="task-canvas" aria-label="任务画布">
      <div className="task-canvas-toolbar">
        <div>
          <button className="task-canvas-back" onClick={onBack}><ChevronLeft size={15} />返回排期</button>
          <span>任务画布</span>
          <strong>{ownerTask.title}</strong>
          <small>{activeItems.length} 项画布内容</small>
        </div>
      </div>

      <div className="task-canvas-board">
        <div className="task-canvas-empty">
          <strong>画布数据结构已按 Mac 对齐</strong>
          <span>旧任务卡片画布已停用。下一步将启用文字和图片随想画布。</span>
        </div>
      </div>
    </section>
  );
}
