import type { PlannerV2Data, TaskV2 } from "./plannerV2";
import type { TaskStatus } from "../types";

const rank: Record<TaskStatus, number> = { "待开始": 0, "规划中": 1, "推进中": 2, "已完成": 3 };
export function advanceTask(task: TaskV2, status: TaskStatus, manual: ReadonlySet<string>): TaskV2 {
  return !manual.has(task.id) && !task.deletedAt && task.status !== "已完成" && rank[status] > rank[task.status]
    ? { ...task, status } : task;
}

/** Automation only advances. Completion always remains an explicit user action. */
export function progressUpdate(data: PlannerV2Data, id: string, patch: Partial<TaskV2>, manual: Set<string>, now: string) {
  const previous = data.tasks.find(task => task.id === id && !task.deletedAt);
  if (!previous) throw new Error("任务已不存在，请保留草稿并重新加载");
  let next = { ...previous, ...patch };
  if (next.end < next.start) next.end = next.start;
  if (!next.title.trim()) throw new Error("请输入任务标题");
  const manualChange = !next.parentTaskId && previous.status !== next.status;
  if (manualChange) manual.add(id);
  if (next.parentTaskId) {
    const parent = data.tasks.find(task => task.id === next.parentTaskId && !task.deletedAt);
    if (!parent || parent.parentTaskId) throw new Error("父任务已不存在");
    next = { ...next, spaceId: parent.spaceId, spaceModuleId: parent.spaceModuleId };
    if (next.status === "推进中" && previous.status !== next.status && !next.startedAt) next.startedAt = now;
    if (next.status === "已完成" && previous.status !== next.status) {
      next.startedAt ||= now; next.completedAt = now;
    }
    if (next.status !== "已完成" && previous.status === "已完成") next.completedAt = null;
  } else if (!manualChange && next.note !== previous.note) next = advanceTask(next, "规划中", manual);
  return { ...data, tasks: data.tasks.map(task => {
    if (task.id === id) return next;
    if (task.id === next.parentTaskId) {
      const executing = next.status !== previous.status && (next.status === "推进中" || next.status === "已完成");
      return advanceTask(task, executing ? "推进中" : next.note !== previous.note ? "规划中" : "待开始", manual);
    }
    if (task.parentTaskId === id && (task.spaceId !== next.spaceId || task.spaceModuleId !== next.spaceModuleId))
      return { ...task, spaceId: next.spaceId, spaceModuleId: next.spaceModuleId };
    return task;
  }) };
}

/** Undo only the edited fields, keep newer server versions and unrelated rows. */
export function applyHistory(current: PlannerV2Data, from: PlannerV2Data, to: PlannerV2Data, now: string): PlannerV2Data {
  const ignored = new Set(["version", "syncStatus", "updatedAt", "lastModifiedBy"]);
  const result = { ...current };
  for (const collection of ["tasks", "spaces", "spaceModules", "cycles"] as const) {
    const source = new Map(from[collection].map(row => [row.id, row]));
    const target = new Map(to[collection].map(row => [row.id, row]));
    const rows = new Map(current[collection].map(row => [row.id, { ...row }]));
    for (const id of new Set([...source.keys(), ...target.keys()])) {
      const a = source.get(id), b = target.get(id), live = rows.get(id);
      if (JSON.stringify(a) === JSON.stringify(b)) continue;
      if (!b) {
        if (live && collection !== "cycles") rows.set(id, { ...live, deletedAt: now, updatedAt: now, syncStatus: "pending_delete" } as typeof live);
        else rows.delete(id);
        continue;
      }
      if (!live) { rows.set(id, { ...b, updatedAt: now, syncStatus: "pending_create", version: 0 } as typeof b); continue; }
      const patch = Object.fromEntries([...new Set([...Object.keys(a ?? {}), ...Object.keys(b)])]
        .filter(key => !ignored.has(key) && (!a || b[key as keyof typeof b] !== a[key as keyof typeof a]))
        .map(key => [key, b[key as keyof typeof b]]));
      rows.set(id, { ...live, ...patch, updatedAt: now, lastModifiedBy: "windows", syncStatus: patch.deletedAt ? "pending_delete" : ("version" in live && live.version === 0) ? "pending_create" : "pending_update" } as typeof live);
    }
    // Each collection is rebuilt without changing its entity type.
    (result[collection] as unknown[]) = [...rows.values()];
  }
  return result;
}
