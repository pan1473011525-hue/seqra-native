import { useEffect, useMemo, useState } from "react";
import { CheckSquare } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import type { TaskStatus } from "../types";
import { useApp } from "./store";
import { addDays, isOverdue, monthDay, parseDay, todayStr } from "./dates";
import { ConfirmDialog, ContextMenu, EmptyState, PrimaryButton, Segmented, type MenuItem } from "./ui";
import { TaskRow } from "./TaskRow";

type DisplayStatus = TaskStatus | "已逾期";
const workflowOrder: DisplayStatus[] = ["待开始", "规划中", "推进中"];
const reviewDescriptions: Record<string, string> = {
  planning: "尚未开始的任务，可以继续安排时间与归属",
  stale: "主任务与子任务均已超过 14 天未更新",
  ready: "子任务已完成，主任务还未标记完成",
};

export function TaskPage(props: { onNewTask: () => void }) {
  const app = useApp();
  const [review, setReview] = useState("all");
  const [doneOpen, setDoneOpen] = useState(false);
  const [menu, setMenu] = useState<{ task: TaskV2; x: number; y: number } | null>(null);
  const [pendingDelete, setPendingDelete] = useState<TaskV2 | null>(null);

  useEffect(() => {
    if (app.executionTasks.some(task => task.id === app.selectedTaskId && task.status === "已完成")) setDoneOpen(true);
  }, [app.selectedTaskId]);

  const { groups, visibleTasks } = useMemo(() => {
    const candidates = app.executionTasks.filter(task => {
      if (review === "planning") return task.status === "待开始";
      const steps = app.stepsOf(task.id);
      if (review === "ready") return task.status !== "已完成" && steps.length > 0 && steps.every(t => t.status === "已完成");
      if (review === "stale") return task.status !== "已完成" && task.status !== "待开始" && [task, ...steps].every(t => Date.parse(t.updatedAt) < parseDay(addDays(todayStr(), -14)).getTime());
      return true;
    });
    const sorted = [...candidates].sort((a, b) =>
      priorityWeight(a) - priorityWeight(b) || a.end.localeCompare(b.end) || a.title.localeCompare(b.title, "zh"));
    const displayStatus = (task: TaskV2): DisplayStatus => isOverdue(task.end, task.status) ? "已逾期" : task.status;
    const hasOverdue = sorted.some(task => displayStatus(task) === "已逾期");
    const order: DisplayStatus[] = hasOverdue
      ? ["已逾期", ...workflowOrder, "已完成"]
      : [...workflowOrder, "已逾期", "已完成"];
    return { groups: order.map(status => ({ status, tasks: sorted.filter(task => displayStatus(task) === status) })), visibleTasks: sorted };
  }, [app.executionTasks, app.stepsOf, review]);

  if (app.executionTasks.length === 0) {
    return (
      <div className="v2-page"><div className="v2-page-inner">
        <EmptyState icon={<CheckSquare size={28} />} title="还没有任务" detail="点击右上角「＋ 新建任务」开始规划"
          action={<PrimaryButton onClick={props.onNewTask}>＋ 新建任务</PrimaryButton>} />
      </div></div>
    );
  }

  const menuItems = (task: TaskV2): MenuItem[] => [
    { label: app.isFocus(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
    { label: "编辑", onSelect: () => window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: task.id })) },
    { label: "移到回收站", danger: true, onSelect: () => setPendingDelete(task) },
  ];

  return (
    <div className="v2-page v2-task-page"><div className="v2-page-inner">
      <div className="v2-task-review"><Segmented value={review} onChange={setReview} options={[{value:"all",label:"全部任务"},{value:"planning",label:"待安排"},{value:"stale",label:"长期未更新"},{value:"ready",label:"待确认完成"}]} /></div>
      {visibleTasks.length === 0 ? <EmptyState icon={<CheckSquare size={28} />} title="没有符合条件的任务" detail="可以切换筛选查看其他任务" /> : review !== "all" ? (
        <section className="v2-task-review-results" aria-label="任务复核结果">
          <p className="v2-task-review-description">{reviewDescriptions[review]}</p>
          {visibleTasks.map(task => <GroupRow key={task.id} task={task} onMenu={(x, y) => setMenu({ task, x, y })} />)}
        </section>
      ) : groups.map(group => {
        if (group.status === "已完成") {
          return (
            <section key={group.status} className="v2-task-group" aria-label={group.status}>
              <button type="button" className="v2-collapse-toggle v2-group-toggle" aria-expanded={doneOpen} onClick={() => setDoneOpen(v => !v)}>已完成 {group.tasks.length} {doneOpen ? "▾" : "▸"}</button>
              {doneOpen ? group.tasks.length ? group.tasks.map(task => <GroupRow key={task.id} task={task} onMenu={(x, y) => setMenu({ task, x, y })} />) : <div className="v2-group-empty">暂无已完成任务</div> : null}
            </section>
          );
        }
        return (
          <section key={group.status} className={`v2-task-group${group.status === "已逾期" ? " v2-task-group-overdue" : ""}`} aria-label={group.status}>
            <header className="v2-group-head"><h2>{group.status}</h2><span className="v2-section-count">{group.tasks.length}</span></header>
            {group.tasks.length === 0 ? <div className="v2-group-empty">暂无任务</div>
              : group.tasks.map(task => <GroupRow key={task.id} task={task} onMenu={(x, y) => setMenu({ task, x, y })} />)}
          </section>
        );
      })}
      {menu ? <ContextMenu x={menu.x} y={menu.y} items={menuItems(menu.task)} onClose={() => setMenu(null)} /> : null}
      {pendingDelete ? <ConfirmDialog title="移到回收站" message={`「${pendingDelete.title}」将保留 15 天，随后自动彻底删除。`} confirmLabel="移入回收站" danger onConfirm={() => { void app.softDeleteTask(pendingDelete); setPendingDelete(null); }} onCancel={() => setPendingDelete(null)} /> : null}
    </div></div>
  );

  function GroupRow(props: { task: TaskV2; onMenu: (x: number, y: number) => void }) {
    const space = app.spaceById(props.task.spaceId);
    return <TaskRow task={props.task} relationLabel={[space?.name, app.branchById(props.task.spaceModuleId)?.name].filter(Boolean).join(" / ")} dateText={monthDay(props.task.end)}
      selected={app.selectedTaskId === props.task.id} onClick={() => app.selectTask(props.task.id)}
      onToggle={() => void app.toggleTaskDone(props.task)} onContextMenu={props.onMenu} />;
  }
}

function priorityWeight(task: TaskV2): number { return task.priority === "高" ? 0 : task.priority === "中" ? 1 : 2; }
