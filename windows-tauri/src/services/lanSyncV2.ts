import type { PlannerV2Data, SpaceModuleV2, SpaceV2, TaskV2 } from "../domain/plannerV2";
import type { LanSyncConfig } from "../types";
import { invoke } from "@tauri-apps/api/core";
import { buildSyncOrigin, getDeviceIdentity, seqraFetch } from "./seqraRequest";

const protocolVersion = 5;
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
      get<TaskV2[]>(`${base}/api/v1/tasks?includeDeleted=1`, config),
      get<SpaceV2[]>(`${base}/api/v1/spaces`, config),
      get<SpaceModuleV2[]>(`${base}/api/v1/space-modules`, config),
      get<DailyPlacementV2[]>(`${base}/api/v1/daily-task-placements`, config),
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
  async push(config: LanSyncConfig, data: PlannerV2Data, _focusByDate: Record<string, string[]> = {}): Promise<LanPushResult> {
    const deviceId = config.deviceId ?? (await getDeviceIdentity()).deviceId;
    const response = await seqraFetch(`${origin(config)}/api/v1/sync/push`, {
      method: "POST", headers: { "Content-Type": "application/json" }, deviceId, certificateSHA256: config.certificateSHA256,
      body: JSON.stringify({ platform: "windows", deviceId, userId: "local_user", syncProtocolVersion: protocolVersion,
        tasks: data.tasks.filter(t => t.syncStatus !== "synced").map(toServerTask),
        spaces: data.spaces.filter(s => s.syncStatus !== "synced").map(toServerSpace),
        spaceModules: data.spaceModules.filter(m => m.syncStatus !== "synced").map(toServerModule) }),
    });
    const body = await response.json() as Api<PushResponse>;
    if (!response.ok || !body.ok || !body.data) throw new Error(body.error?.message ?? `同步失败 (${response.status})`);
    // Return accepted workspace versions before flushing the focus outbox. A
    // separate focus failure must never lose successful workspace acknowledgements.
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
    const before = { tasks: tasks.data, spaces: spaces.data, spaceModules: spaceModules.data, cycles: local.cycles };
    const normalized = normalizeSyncRelations(before);
    const conflicts = [...tasks.conflicts, ...spaces.conflicts, ...spaceModules.conflicts];
    for (const task of normalized.tasks) {
      const previous = before.tasks.find(t => t.id === task.id);
      const pendingLocal = local.tasks.find(t => t.id === task.id && t.syncStatus !== 'synced');
      if (pendingLocal && previous && !sameRelations(previous, task) && !conflicts.some(c => c.entity === 'task' && c.id === task.id)) {
        const server = remote.tasks.find(t => t.id === task.id);
        conflicts.push({ entity: 'task', id: task.id, reason: '所属空间、分支或父任务已变化，已保留任务内容并调整到有效归属', serverVersion: server?.version, remote: server });
      }
    }
    return { data: normalized, conflicts, placements: [] };
  },
};

function sameRelations(a: TaskV2, b: TaskV2): boolean {
  return ['spaceId','spaceModuleId','parentTaskId'].every(key => (a[key as keyof TaskV2] ?? null) === (b[key as keyof TaskV2] ?? null));
}

/** Normalize a merged graph without dropping any task content. A tombstoned
 * parent remains available for restoration; only genuinely missing/nested
 * parents are detached. Child assignments always follow their surviving root. */
export function normalizeSyncRelations(input: PlannerV2Data): PlannerV2Data {
  const aliveSpaces = new Set(input.spaces.filter(s => !s.deletedAt).map(s => s.id));
  const branches = new Map(input.spaceModules.filter(b => !b.deletedAt && aliveSpaces.has(b.spaceId)).map(b => [b.id,b]));
  const original = new Map(input.tasks.map(t => [t.id,t]));
  const tasks = input.tasks.map(task => {
    const next = { ...task };
    if (next.spaceId && !aliveSpaces.has(next.spaceId)) { next.spaceId = null; next.spaceModuleId = null; }
    if (next.spaceModuleId && branches.get(next.spaceModuleId)?.spaceId !== next.spaceId) next.spaceModuleId = null;
    const parent = next.parentTaskId ? original.get(next.parentTaskId) : undefined;
    if (next.parentTaskId && (!parent || parent.parentTaskId)) { next.parentTaskId = null; next.stepOrder = 0; }
    return next;
  });
  const byId = new Map(tasks.map(t => [t.id,t]));
  for (const task of tasks) {
    const parent = task.parentTaskId ? byId.get(task.parentTaskId) : undefined;
    if (parent) { task.spaceId = parent.spaceId ?? null; task.spaceModuleId = parent.spaceModuleId ?? null; }
    if (!sameRelations(original.get(task.id)!, task)) {
      task.syncStatus = task.version ? 'pending_update' : 'pending_create';
      task.updatedAt = new Date().toISOString(); task.lastModifiedBy = 'windows';
    }
  }
  return { ...input, tasks };
}

interface PushResponse {
  accepted: Array<{ id: string; status: string; version: number; task: any }>;
  rejected: Array<{ id: string | null; reason: string; serverVersion?: number; task?: any }>;
  spaceAccepted: Array<{ id: string; status: string; version: number; entity: any }>;
  spaceRejected: Array<{ id: string | null; reason: string; serverVersion?: number; entity?: any }>;
  moduleAccepted: Array<{ id: string; status: string; version: number; entity: any }>;
  moduleRejected: Array<{ id: string | null; reason: string; serverVersion?: number; entity?: any }>;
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
      return { ...task, ...(localTask ? { startedAt: task.startedAt === undefined ? localTask.startedAt : task.startedAt, completedAt: task.completedAt === undefined ? localTask.completedAt : task.completedAt } : {}), ...(localTask?.purgedAt && task.deletedAt ? { purgedAt: localTask.purgedAt } : {}) };
    }),
  };
}

function reconcile(input: PlannerV2Data, response: PushResponse): LanPushResult {
  // Never mutate a React snapshot or a caller's undo history during reconciliation.
  const data = { ...input, tasks: input.tasks.map(t => ({ ...t })), spaces: input.spaces.map(s => ({ ...s })), spaceModules: input.spaceModules.map(m => ({ ...m })) };
  const taskById = new Map(data.tasks.map(task => [task.id, task]));
  for (const entry of response.accepted ?? []) {
    const local = taskById.get(entry.id);
    const row = entry.task;
    if (local && row) Object.assign(local, { ...fromServerTask(row), purgedAt: row.deleted_at ? local.purgedAt : null, startedAt: row.started_at === undefined ? local.startedAt : row.started_at, completedAt: row.completed_at === undefined ? local.completedAt : row.completed_at, version: entry.version ?? row.version ?? local.version });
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
    ...(response.rejected ?? []).map(item => ({ entity: "task" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion, remote: item.task ? fromServerTask(item.task) : undefined })),
    ...(response.spaceRejected ?? []).map(item => ({ entity: "space" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion, remote: item.entity ? fromServerSpace(item.entity) : undefined })),
    ...(response.moduleRejected ?? []).map(item => ({ entity: "spaceModule" as const, id: item.id, reason: item.reason, serverVersion: item.serverVersion, remote: item.entity ? fromServerModule(item.entity) : undefined })),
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
    const localDirty = localItem.syncStatus !== "synced";
    if (!localDirty) return remoteItem;
    if (sameContent(entity, localItem, remoteItem)) return remoteItem;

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

function sameContent(entity: SyncEntity, a: Syncable, b: Syncable): boolean {
  const keys = entity === 'task'
    ? ['title','note','status','priority','noteColor','owner','start','end','order','spaceId','spaceModuleId','cycleId','parentTaskId','stepOrder','startedAt','completedAt','deletedAt']
    : entity === 'space' ? ['name','description','color','icon','deletedAt'] : ['spaceId','name','sortOrder','deletedAt'];
  return keys.every(key => ((a as unknown as Record<string,unknown>)[key] ?? null) === ((b as unknown as Record<string,unknown>)[key] ?? null));
}

function fromServerTask(value: any): TaskV2 { return { id:value.id,title:value.title ?? "",note:value.description ?? "",status:value.status ?? "待开始",priority:value.priority ?? "中",noteColor:value.note_color ?? "paper",owner:value.owner_name ?? "我",ownerId:value.owner_id ?? null,start:value.start_date,end:value.due_date,order:value.sort_order ?? 0,spaceId:value.project_id ?? null,spaceModuleId:value.space_module_id ?? null,cycleId:value.cycle_id ?? null,parentTaskId:value.parent_task_id ?? null,stepOrder:value.step_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,startedAt:value.started_at,completedAt:value.completed_at,deletedAt:value.deleted_at ?? null,purgedAt:null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function fromServerSpace(value: any): SpaceV2 { return { id:value.id,name:value.name,description:value.description ?? "",color:value.color ?? null,icon:value.icon ?? "folder",createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function fromServerModule(value: any): SpaceModuleV2 { return { id:value.id,spaceId:value.project_id,name:value.name,sortOrder:value.sort_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null,version:value.version ?? 1,syncStatus:"synced",lastModifiedBy:value.last_modified_by ?? "desktop" }; }
function toServerTask(task: TaskV2) { return { id:task.id,title:task.title,description:task.note,status:task.status,priority:task.priority,note_color:task.noteColor,owner_id:task.ownerId ?? "local_user",owner_name:task.owner,project_id:task.spaceId ?? null,space_module_id:task.spaceModuleId ?? null,cycle_id:task.cycleId ?? null,parent_task_id:task.parentTaskId ?? null,step_order:task.stepOrder,start_date:task.start,due_date:task.end,created_at:task.createdAt,updated_at:task.updatedAt,started_at:task.startedAt ?? null,completed_at:task.completedAt ?? null,deleted_at:task.deletedAt ?? null,version:task.version,last_modified_by:task.lastModifiedBy,sync_status:task.syncStatus,sort_order:task.order }; }
function toServerSpace(space: SpaceV2) { return { id:space.id,name:space.name,description:space.description,color:space.color ?? null,icon:space.icon ?? "folder",created_at:space.createdAt,updated_at:space.updatedAt,deleted_at:space.deletedAt ?? null,version:space.version,last_modified_by:space.lastModifiedBy,sync_status:space.syncStatus }; }
function toServerModule(branch: SpaceModuleV2) { return { id:branch.id,project_id:branch.spaceId,name:branch.name,sort_order:branch.sortOrder,created_at:branch.createdAt,updated_at:branch.updatedAt,deleted_at:branch.deletedAt ?? null,version:branch.version,last_modified_by:branch.lastModifiedBy,sync_status:branch.syncStatus }; }
const origin = buildSyncOrigin;
async function get<T>(url: string, config: LanSyncConfig): Promise<T> {
  const r = await seqraFetch(url, config);
  const b = await r.json() as Api<T>;
  if (!r.ok || !b.ok || !b.data) throw new Error(b.error?.message ?? `请求失败 (${r.status})`);
  return b.data;
}

function fromServerPlacement(value: any): DailyPlacementV2 { return { id:value.id,date:value.date,taskId:value.task_id,sortOrder:value.sort_order ?? 0,createdAt:value.created_at,updatedAt:value.updated_at,deletedAt:value.deleted_at ?? null }; }

export interface DailyFocusMutation { id: string; date: string; taskId: string; kind: 'add' | 'remove' | 'reorder'; orderedTaskIds?: string[]; }

/** Replays only explicit local intentions. It never treats a cached date as a
 * complete replacement, so another device's newly added focus survives. */
export async function syncFocusMutations(config: LanSyncConfig): Promise<number> {
  const mutations = await invoke<DailyFocusMutation[]>("load_daily_focus_outbox_v2");
  if (!mutations.length) return 0;
  const base = origin(config);
  let remote = (await get<any[]>(`${base}/api/v1/daily-task-placements`, config)).map(fromServerPlacement);
  let count = 0;
  for (const mutation of mutations) {
    const existing = remote.find(p => p.date === mutation.date && p.taskId === mutation.taskId);
    let response: Response | null = null;
    if (mutation.kind === 'add') {
      response = await seqraFetch(`${base}/api/v1/daily-task-placements`, { ...config, method: 'POST', body: JSON.stringify({ date: mutation.date, task_id: mutation.taskId }) });
    } else if (mutation.kind === 'remove' && existing && !existing.deletedAt) {
      response = await seqraFetch(`${base}/api/v1/daily-task-placements/${encodeURIComponent(existing.id)}`, { ...config, method: 'DELETE' });
    } else if (mutation.kind === 'reorder') {
      const active = remote.filter(p => p.date === mutation.date && !p.deletedAt).sort((a,b) => a.sortOrder - b.sortOrder);
      const order = mutation.orderedTaskIds ?? [];
      const wanted = order.map(id => active.find(p => p.taskId === id)).filter((p): p is DailyPlacementV2 => !!p);
      const combined = [...wanted, ...active.filter(p => !order.includes(p.taskId))];
      if (combined.length) response = await seqraFetch(`${base}/api/v1/daily-task-placements/reorder`, { ...config, method: 'PATCH', body: JSON.stringify({ date: mutation.date, items: combined.map((p,i) => ({ id: p.id, sort_order: i })) }) });
    }
    if (response) {
      const body = await response.json() as Api<any>;
      if (!response.ok || !body.ok) throw new Error(body.error?.message ?? `今日重点同步失败 (${response.status})`);
      if (mutation.kind !== 'reorder' && body.data) {
        const updated = fromServerPlacement(body.data);
        remote = [...remote.filter(p => p.id !== updated.id), updated];
      }
    }
    await invoke("acknowledge_daily_focus_outbox_v2", { ids: [mutation.id] });
    count++;
  }
  return count;
}
