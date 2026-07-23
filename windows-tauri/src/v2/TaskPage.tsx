import { useMemo, useState } from "react";
import { CheckSquare } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import type { TaskStatus } from "../types";
import { useApp } from "./store";
import { spaceColor } from "./theme";
import { ConfirmDialog, ContextMenu, EmptyState, PrimaryButton, type MenuItem } from "./ui";
import { TaskRow } from "./TaskRow";

const groupOrder: TaskStatus[] = ["规划中", "推进中", "待开始", "已完成"];

export function TaskPage(props: { onNewTask: () => void }) {
  const app = useApp();
  const [doneOpen, setDoneOpen] = useState(false);
  const [menu, setMenu] = useState<{ task: TaskV2; x: number; y: number } | null>(null);
  const [pendingDelete, setPendingDelete] = useState<TaskV2 | null>(null);

  const groups = useMemo(() => {
    const sorted = [...app.executionTasks].sort((a, b) =>
      priorityWeight(a) - priorityWeight(b) || a.end.localeCompare(b.end) || a.title.localeCompare(b.title, "zh"));
    return groupOrder.map(status => ({ status, tasks: sorted.filter(t => t.status === status) }));
  }, [app.executionTasks]);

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
    <div className="v2-page"><div className="v2-page-inner">
      {groups.map(group => {
        if (group.status === "已完成") {
          return (
            <section key={group.status} className="v2-task-group">
              <button type="button" className="v2-collapse-toggle v2-group-toggle" onClick={() => setDoneOpen(v => !v)}>已完成 {group.tasks.length} {doneOpen ? "▾" : "▸"}</button>
              {doneOpen ? group.tasks.map(task => <GroupRow key={task.id} task={task} onMenu={(x, y) => setMenu({ task, x, y })} />) : null}
            </section>
          );
        }
        return (
          <section key={group.status} className="v2-task-group">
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
    return <TaskRow task={props.task} chipLabel={space?.name} chipColor={space ? spaceColor(app.spaceIndex(space.id)) : undefined}
      selected={app.selectedTaskId === props.task.id} onClick={() => app.selectTask(props.task.id)}
      onToggle={() => void app.toggleTaskDone(props.task)} onContextMenu={props.onMenu} />;
  }
}

function priorityWeight(task: TaskV2): number { return task.priority === "高" ? 0 : task.priority === "中" ? 1 : 2; }
