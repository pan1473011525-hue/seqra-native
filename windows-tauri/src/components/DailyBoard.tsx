import { CalendarDays, ChevronLeft, Plus, Search, X } from "lucide-react";
import { useMemo, useState } from "react";
import { TaskCard } from "./TaskCard";
import type { DensityMode, PlannerTask } from "../types";

interface DailyBoardProps {
  tasks: PlannerTask[];
  availableTasks: PlannerTask[];
  addedTaskIds: string[];
  density: DensityMode;
  today: string;
  onAdd: () => void;
  onAddTask: (taskId: string) => void;
  onRemoveTask: (taskId: string) => void;
  onEdit: (task: PlannerTask) => void;
  onUpdate: (task: PlannerTask) => void;
  onDelete: (task: PlannerTask) => void;
  onDragStart: (id: string) => void;
  onDrop: (task: PlannerTask) => void;
  modules: string[];
  onOpenCanvas: (task: PlannerTask) => void;
  onBack: () => void;
}

export function DailyBoard(props: DailyBoardProps) {
  const [addingOpen, setAddingOpen] = useState(false);
  const doneCount = props.tasks.filter((task) => task.status === "已完成").length;
  const activeCount = props.tasks.length - doneCount;

  return (
    <section className="daily-board" aria-label="今日任务">
      <header className="board-header">
        <div className="board-heading">
          <button type="button" className="subpage-back" onClick={props.onBack}><ChevronLeft size={16} />返回</button>
          <div>
            <span className="board-kicker"><CalendarDays size={14} />{props.today}</span>
            <h1>今日任务</h1>
            <p>手动从未完成任务中添加，形成今天的临时看板。</p>
          </div>
        </div>
        <div className="board-actions">
          <button className="board-secondary-action" onClick={() => setAddingOpen(true)}><Plus size={14} />添加任务</button>
          <button className="board-primary-action" onClick={props.onAdd}>新增今日任务</button>
        </div>
      </header>

      <div className="daily-metrics" aria-label="今日任务统计">
        <BoardMetric label="今日任务" value={props.tasks.length} />
        <BoardMetric label="未完成" value={activeCount} />
        <BoardMetric label="已完成" value={doneCount} />
      </div>

      {props.tasks.length === 0 ? (
        <div className="board-empty">
          <strong>今天还没有任务</strong>
          <p>从未完成任务中添加今日任务。</p>
          <button onClick={() => setAddingOpen(true)}>添加任务</button>
        </div>
      ) : (
        <section className={`task-grid ${props.density}`} aria-label="今日任务列表">
          {props.tasks.map((task) => (
            <div className="daily-card-shell" key={task.id}>
              <div className="daily-card-tools">
                <button onClick={() => props.onRemoveTask(task.id)}>从今日移除</button>
              </div>
              <TaskCard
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
                modules={props.modules}
                onOpenCanvas={props.onOpenCanvas}
              />
            </div>
          ))}
        </section>
      )}

      {addingOpen ? (
        <DailyAddPanel
          tasks={props.availableTasks}
          addedTaskIds={props.addedTaskIds}
          today={props.today}
          onAdd={props.onAddTask}
          onClose={() => setAddingOpen(false)}
        />
      ) : null}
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

function DailyAddPanel(props: {
  tasks: PlannerTask[];
  addedTaskIds: string[];
  today: string;
  onAdd: (taskId: string) => void;
  onClose: () => void;
}) {
  const [query, setQuery] = useState("");
  const filteredTasks = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return props.tasks;
    return props.tasks.filter((task) => [task.title, task.module, task.owner, task.status, task.note].join(" ").toLowerCase().includes(q));
  }, [props.tasks, query]);

  return (
    <div className="dialog-backdrop" role="presentation" onMouseDown={props.onClose}>
      <section className="daily-add-panel" role="dialog" aria-modal="true" aria-label="添加任务到今日" onMouseDown={(event) => event.stopPropagation()}>
        <header>
          <div>
            <h2>添加任务到今日</h2>
            <p>{props.today}</p>
          </div>
          <button type="button" aria-label="关闭" onClick={props.onClose}><X size={16} /></button>
        </header>

        <label className="daily-add-search">
          <Search size={15} />
          <input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="搜索任务、模块、负责人" autoFocus />
        </label>

        {filteredTasks.length === 0 ? (
          <div className="daily-add-empty">
            <strong>{query.trim() ? "没有匹配的任务" : "没有可添加的未完成任务"}</strong>
            <p>添加来源为所有未删除且状态不是已完成的任务。</p>
          </div>
        ) : (
          <div className="daily-add-list">
            {filteredTasks.map((task) => {
              const added = props.addedTaskIds.includes(task.id);
              return (
                <div className={`daily-add-row priority-${task.priority}`} key={task.id}>
                  <i />
                  <div>
                    <strong>{task.title}</strong>
                    <span>{task.status} · {task.module} · {task.owner}</span>
                  </div>
                  {added ? (
                    <span className="daily-added-badge">已添加</span>
                  ) : (
                    <button onClick={() => props.onAdd(task.id)}>添加</button>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
