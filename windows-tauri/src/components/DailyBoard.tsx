import { CalendarDays } from "lucide-react";
import { TaskCard } from "./TaskCard";
import type { DensityMode, PlannerTask } from "../types";

interface DailyBoardProps {
  tasks: PlannerTask[];
  density: DensityMode;
  today: string;
  totalTasks: number;
  onAdd: () => void;
  onEdit: (task: PlannerTask) => void;
  onUpdate: (task: PlannerTask) => void;
  onDelete: (task: PlannerTask) => void;
  onDragStart: (id: string) => void;
  onDrop: (task: PlannerTask) => void;
}

export function DailyBoard(props: DailyBoardProps) {
  const doneCount = props.tasks.filter((task) => task.status === "已完成").length;
  const activeCount = props.tasks.length - doneCount;

  return (
    <section className="daily-board" aria-label="今日任务">
      <header className="board-header">
        <div>
          <span className="board-kicker"><CalendarDays size={14} />{props.today}</span>
          <h2>今日任务</h2>
          <p>显示日期区间覆盖今天的任务，优先处理未完成事项。</p>
        </div>
        <button className="board-primary-action" onClick={props.onAdd}>新增今日任务</button>
      </header>

      <div className="daily-metrics" aria-label="今日任务统计">
        <BoardMetric label="今日任务" value={props.tasks.length} />
        <BoardMetric label="未完成" value={activeCount} />
        <BoardMetric label="已完成" value={doneCount} />
      </div>

      {props.tasks.length === 0 ? (
        <div className="board-empty">
          <strong>今天还没有任务</strong>
          <p>{props.totalTasks > 0 ? "没有开始和截止日期覆盖今天的任务。" : "点击右下角或上方按钮添加今日任务。"}</p>
          <button onClick={props.onAdd}>新增任务</button>
        </div>
      ) : (
        <section className={`task-grid ${props.density}`} aria-label="今日任务列表">
          {props.tasks.map((task) => (
            <TaskCard
              key={task.id}
              task={task}
              density={props.density}
              quickView="当前周期"
              onEdit={props.onEdit}
              onUpdate={props.onUpdate}
              onDelete={props.onDelete}
              onRestore={() => undefined}
              onPermanentDelete={() => undefined}
              onMove={() => undefined}
              onDragStart={props.onDragStart}
              onDrop={props.onDrop}
            />
          ))}
        </section>
      )}
    </section>
  );
}

function BoardMetric(props: { label: string; value: number }) {
  return (
    <div className="board-metric">
      <span>{props.label}</span>
      <strong>{props.value}</strong>
    </div>
  );
}
