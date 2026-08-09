import type { PlannerV2Data, SpaceModuleV2, SpaceV2, TaskV2 } from "../domain/plannerV2";
import type { LanSyncConfig } from "../types";
import { getDeviceIdentity, seqraFetch } from "./seqraRequest";

const protocolVersion = 3;
type Api<T> = { ok: boolean; data?: T; error?: { message?: string } };

export type SyncEntity = "task" | "space" | "spaceModule";
export interface DailyPlacementV2 { id: string; date: string; taskId: string; sortOrder: number; createdAt: string; updatedAt: string; deletedAt?: string | null; }
export interface LanSyncConflict {
  entity: SyncEntity;
  id: string | null;
  reason: string;
  serverVersion?: number;
  /** The exact server row is retained so the UI can explicitly choose it. */
  remote?: TaskV2 | SpaceV2 | SpaceModuleV2;
}
export interface LanPushResult { data: PlannerV2Data; conflicts: LanSyncConflict[]; }
export interface LanPullResult { data: PlannerV2Data; placements: DailyPlacementV2[]; conflicts: LanSyncConflict[]; }

/** 2.0-only LAN adapter. It deliberately has no module DTO or fallback value. */
export const lanSyncV2 = {
  async pull(config: LanSyncConfig): Promise<LanPullResult> {
    const base = origin(config);
    const [tasks, spaces, spaceModules, placements] = await Promise.all([
      get<TaskV2[]>(`${base}/api/v1/tasks?includeDeleted=1`, config.deviceId),
      get<SpaceV2[]>(`${base}/api/v1/spaces`, config.deviceId),
      get<SpaceModuleV2[]>(`${base}/api/v1/space-modules`, config.deviceId),
      get<DailyPlacementV2[]>(`${base}/api/v1/daily-task-placements`, config.deviceId),
    ]);
    return {
      data: { tasks: tasks.map(fromServerTask), spaces: spaces.map(fromServerSpace), spaceModules: spaceModules.map(fromServerModule), cycles: [] },
      placements: placements.map(fromServerPlacement),
      conflicts: [],
    };
  },

  /**
   * Pushes dirty entities only, then reconciles the local copy
   * with the server's response: accepted rows get their server version and a
   * `synced` status, rejected rows stay dirty and are reported as conflicts so
   * the caller can surface them instead of silently drifting.
   */
  async push(config: LanSyncConfig, data: PlannerV2Data, focusByDate: Record<string, string[]> = {}): Promise<LanPushResult> {
    const deviceId = config.deviceId ?? (await getDeviceIdentity()).deviceId;
    const response = await seqraFetch(`${origin(config)}/api/v1/sync/push`, {
      method: "POST", headers: { "Content-Type": "application/json" }, deviceId,
      body: JSON.stringify({ platform: "windows", deviceId, userId: "local_user", syncProtocolVersion: protocolVersion,
        tasks: data.tasks.filter(t => t.syncStatus !== "synced").map(toServerTask),
        spaces: data.spaces.filter(s => s.syncStatus !== "synced").map(toServerSpace),
        spaceModules: data.spaceModules.filter(m => m.syncStatus !== "synced").map(toServerModule) }),
    });
    const body = await response.json() as Api<PushResponse>;
    if (!response.ok || !body.ok || !body.data) throw new Error(body.error?.message ?? `同步失败 (${response.status})`);
    await syncDailyPlacements(config, deviceId, focusByDate);
    return reconcile(data, body.data);
  },

  /**
   * Merges a pulled snapshot into local data. Remote wins by default; a locally
   * dirty entity is only kept when it is newer than the server copy, so pending
   * edits are never silently overwritten.
   */
  merge(local: PlannerV2Data, remote: PlannerV2Data): LanPullResult {
    const tasks = mergeTasks(local.tasks, remote.tasks);
    const spaces = mergeById("space", local.spaces, remote.spaces);
    const spaceModules = mergeById("spaceModule", local.spaceModules, remote.spaceModules);
    return {
      data: { tasks: tasks.data, spaces: spaces.data, spaceModules: spaceModules.data, cycles: local.cycles },
      conflicts: [...tasks.conflicts, ...spaces.conflicts, ...spaceModules.conflicts],
      placements: [],
    };
  },
};

interface PushResponse {
  accepted: Array<{ id: string; status: string; version: number; task: any }>;
  rejected: Array<{ id: string | null; reason: string; serverVersion?: number }>;
  spaceAccepted: Array<{ id: string; status: string; version: number; entity: any }>;
  spaceRejected: Array<{ id: string | null; reason: string; serverVersion?: number }>;
  moduleAccepted: Array<{ id: string; status: string; version: number; entity: any }>;
  moduleRejected: Array<{ id: string | null; reason: string; serverVersion?: number }>;
}

function mergeTasks(local: TaskV2[], remote: TaskV2[]): { data: TaskV2[]; conflicts: LanSyncConflict[] } {
  const localById = new Map(local.map(task => [task.id, task]));
  const merged = mergeById("task", local, remote);
  return {
    ...merged,
    data: merged.data.map(task => {
    const localTask = localById.get(task.id);
    // `purgedAt` is a Windows-only presentation marker. Keep it alongside a
    // synced tombstone so a manual purge cannot be resurrected by the next pull.
      return localTask?.purgedAt && task.deletedAt ? { ...task, purgedAt: localTask.purgedAt } : task;
    }),
  };
}

function reconcile(data: PlannerV2Data, response: PushResponse): LanPushResult {
  const taskById = new Map(data.tasks.map(task => [task.id, task]));
  for (const entry of response.accepted ?? []) {
    const local = taskById.get(entry.id);
    const row = entry.task;
    if (local && row) Object.assign(local, { ...fromServerTask(row), version: entry.version ?? row.version ?? local.version });
  }
  const spaceById = new Map(data.spaces.map(space => [space.id, space]));
  for (const entry of response.spaceAccepted ?? []) {
    const local = spaceById.get(entry.id);
    const row = entry.entity;
    if (local && row) Object.assign(local, fromServerSpace(row));
  }
  const moduleById = new Map(data.spaceModules.map(branch => [branch.id, branch]));
  for (const entry of response.moduleAccepted ?? []) {
    const local = moduleById.get(entry.id);
    const row = entry.entity;
    if (local && row) Object.assign(local, fromServerModule(row));
  }
  const conflicts: LanSyncConflict[] = [
    ...(response.rejected ?? []).map(item => ({ entity: "task" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion })),
    ...(response.spaceRejected ?? []).map(item => ({ entity: "space" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion })),
    ...(response.moduleRejected ?? []).map(item => ({ entity: "spaceModule" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion })),
  ];
  return { data: { ...data }, conflicts };
}

type Syncable = { id: string; updatedAt: string; version?: number; syncStatus?: string };
function mergeById<T extends Syncable>(entity: SyncEntity, local: T[], remote: T[]): { data: T[]; conflicts: LanSyncConflict[] } {
  const localById = new Map(local.map(item => [item.id, item]));
  const conflicts: LanSyncConflict[] = [];
  const merged = remote.map(remoteItem => {
    const localItem = localById.get(remoteItem.id);
    if (!localItem) return remoteItem;
    const localDirty = "syncStatus" in localItem && localItem.syncStatus !== "synced";
    if (!localDirty) return remoteItem;

    // A pull must never silently discard a pending local edit.  Keep it and
    // let the user choose when the server has advanced past its base version.
    const remoteAdvanced = (remoteItem.version ?? 0) > (localItem.version ?? 0)
      || remoteItem.updatedAt > localItem.updatedAt;
    if (remoteAdvanced) {
      conflicts.push({ entity, id: localItem.id, reason: "服务端存在较新的修改", serverVersion: remoteItem.version, remote: remoteItem as unknown as TaskV2 | SpaceV2 | SpaceModuleV2 });
    }
    return localItem;
  });
  for (const localItem of local) {
    if (!remote.some(remoteItem => remoteItem.id === localItem.id)) merged.push(localItem);
  }
  return { data: merged, conflicts };
}

function fromServerTask(value: any): TaskV2 { return { id:value.id,title:value.title ?? "",note:value.description ?? "",status:value.status ?? "待开始",priority:value.priority ?? "中",noteColor:value.note_color ?? "paper",owner:value.owner_name ?? "我",ownerId:value.owner_id ?? null,start:value.start_date,end:value.due_date,order:value.sort_order ?? 0,spaceId:value.project_id ?? null,spaceModuleId:value.space_module_id ?? null,cycleId:value.cycle_id ?? null,parentTaskId:value.parent_task_id ?? null,stepOrder:value.step_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null,purgedAt:null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function fromServerSpace(value: any): SpaceV2 { return { id:value.id,name:value.name,description:value.description ?? "",color:value.color ?? null,icon:value.icon ?? "folder",createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function fromServerModule(value: any): SpaceModuleV2 { return { id:value.id,spaceId:value.project_id,name:value.name,sortOrder:value.sort_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function toServerTask(task: TaskV2) { return { id:task.id,title:task.title,description:task.note,status:task.status,priority:task.priority,note_color:task.noteColor,owner_id:task.ownerId ?? "local_user",owner_name:task.owner,project_id:task.spaceId ?? null,space_module_id:task.spaceModuleId ?? null,cycle_id:task.cycleId ?? null,parent_task_id:task.parentTaskId ?? null,step_order:task.stepOrder,start_date:task.start,due_date:task.end,created_at:task.createdAt,updated_at:task.updatedAt,deleted_at:task.deletedAt ?? null,version:task.version,last_modified_by:task.lastModifiedBy,sync_status:task.syncStatus,sort_order:task.order }; }
function toServerSpace(space: SpaceV2) { return { id:space.id,name:space.name,description:space.description,color:space.color ?? null,icon:space.icon ?? "folder",created_at:space.createdAt,updated_at:space.updatedAt,deleted_at:space.deletedAt ?? null,version:space.version,last_modified_by:space.lastModifiedBy,sync_status:space.syncStatus }; }
function toServerModule(branch: SpaceModuleV2) { return { id:branch.id,project_id:branch.spaceId,name:branch.name,sort_order:branch.sortOrder,created_at:branch.createdAt,updated_at:branch.updatedAt,deleted_at:branch.deletedAt ?? null,version:branch.version,last_modified_by:branch.lastModifiedBy,sync_status:branch.syncStatus }; }
function origin(config: LanSyncConfig) { const host=config.host.trim(); if(!host) throw new Error("请先输入服务器地址"); const url=new URL(/^https?:\/\//.test(host)?host:`http://${host}`); if(!url.port)url.port=config.port || "3100"; return url.origin; }
async function get<T>(url: string, deviceId?: string): Promise<T> {
  const r = await seqraFetch(url, { deviceId });
  const b = await r.json() as Api<T>;
  if (!r.ok || !b.ok || !b.data) throw new Error(b.error?.message ?? `请求失败 (${r.status})`);
  return b.data;
}

function fromServerPlacement(value: any): DailyPlacementV2 { return { id:value.id,date:value.date,taskId:value.task_id,sortOrder:value.sort_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null }; }

/**
 * Keeps the daily focus (今日重点) in sync with the shared server using the
 * same soft-delete contract as the macOS client: upsert local placements
 * (server is idempotent per date+task), tombstone server placements this
 * machine removed for a date it already tracks locally.
 */
async function syncDailyPlacements(config: LanSyncConfig, deviceId: string, focusByDate: Record<string, string[]>): Promise<void> {
  const base = origin(config);
  const remote = await get<DailyPlacementV2[]>(`${base}/api/v1/daily-task-placements`, deviceId);
  const active = remote.filter(p => !p.deletedAt);
  const remoteByKey = new Map(active.map(p => [`${p.date}:${p.taskId}`, p]));

  for (const [date, taskIds] of Object.entries(focusByDate)) {
    for (const taskId of taskIds) {
      if (remoteByKey.has(`${date}:${taskId}`)) continue;
      const r = await seqraFetch(`${base}/api/v1/daily-task-placements`, {
        method: "POST", headers: { "Content-Type": "application/json" }, deviceId,
        body: JSON.stringify({ date, task_id: taskId }),
      });
      if (!r.ok) throw new Error(`今日重点同步失败 (${r.status})`);
    }
  }

  const localByDate = new Map<string, Set<string>>();
  for (const [date, taskIds] of Object.entries(focusByDate)) localByDate.set(date, new Set(taskIds));
  for (const placement of active) {
    const localSet = localByDate.get(placement.date);
    if (localSet && !localSet.has(placement.taskId)) {
      const r = await seqraFetch(`${base}/api/v1/daily-task-placements/${encodeURIComponent(placement.id)}`, { method: "DELETE", deviceId });
      if (!r.ok) throw new Error(`今日重点移除同步失败 (${r.status})`);
    }
  }
}
