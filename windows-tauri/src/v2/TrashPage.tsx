import { useMemo, useState } from "react";
import { Trash2 } from "lucide-react";
import { useApp } from "./store";
import { parseDay } from "./dates";
import { ConfirmDialog, EmptyState, SecondaryButton } from "./ui";

export function TrashPage() {
  const app = useApp();
  const [confirm, setConfirm] = useState<null | { kind: "empty" } | { kind: "delete"; taskId: string; title: string }>(null);
  const deleted = useMemo(() => {
    const cutoff = Date.now() - 15 * 86400000;
    return app.data.tasks
      .filter(t => t.deletedAt && !t.purgedAt && Date.parse(t.deletedAt) > cutoff && !t.parentTaskId)
      .sort((a, b) => (b.deletedAt ?? "").localeCompare(a.deletedAt ?? ""));
  }, [app.data.tasks]);

  if (deleted.length === 0) {
    return (
      <div className="v2-page"><div className="v2-page-inner">
        <EmptyState icon={<Trash2 size={28} />} title="回收站是空的" detail="删除的任务会在这里保留 15 天，可随时恢复。" />
      </div></div>
    );
  }

  return (
    <div className="v2-page"><div className="v2-page-inner">
      <div className="v2-trash-head">
        <p className="v2-trash-note">任务将在 15 天后自动彻底删除</p>
        <SecondaryButton danger onClick={() => setConfirm({ kind: "empty" })}>清空回收站</SecondaryButton>
      </div>
      <div className="v2-trash-list">
        {deleted.map(task => {
          const space = app.data.spaces.find(s => s.id === task.spaceId);
          const deletedDay = task.deletedAt ? task.deletedAt.slice(0, 10) : "";
          const d = deletedDay ? parseDay(deletedDay) : null;
          return (
            <div key={task.id} className="v2-trash-row">
              <div className="v2-trash-text">
                <div className="v2-trash-title">{task.title}</div>
                <div className="v2-trash-meta">删除于 {d ? `${d.getMonth() + 1}月${d.getDate()}日` : "—"}{space ? ` · ${space.name}` : ""}</div>
              </div>
              <SecondaryButton height={26} onClick={() => void app.restoreTask(task)}>恢复</SecondaryButton>
              <button type="button" className="v2-link-danger" onClick={() => setConfirm({ kind: "delete", taskId: task.id, title: task.title })}>彻底删除</button>
            </div>
          );
        })}
      </div>
      {confirm?.kind === "empty" ? (
        <ConfirmDialog title="清空回收站" message={`回收站中的 ${deleted.length} 项任务将被彻底删除，无法恢复。`} confirmLabel="清空回收站" danger
          onConfirm={() => { setConfirm(null); void app.emptyTrash(); }} onCancel={() => setConfirm(null)} />
      ) : confirm?.kind === "delete" ? (
        <ConfirmDialog title="彻底删除" message={`「${confirm.title}」将被彻底删除，无法恢复。`} confirmLabel="彻底删除" danger
          onConfirm={() => { const task = app.data.tasks.find(t => t.id === confirm.taskId); setConfirm(null); if (task) void app.hardDeleteTask(task); }} onCancel={() => setConfirm(null)} />
      ) : null}
    </div></div>
  );
}
