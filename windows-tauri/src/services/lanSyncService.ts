import type { DailyTaskPlacement, LanPairingInfo, LanSyncConfig, LanSyncHealth, LanSyncPullResult, LanSyncPushResult, NoteColor, PlannerData, PlannerModule, PlannerTask, SyncRejectedTask, TaskPriority, TaskStatus } from "../types";
import { buildSyncOrigin, getDeviceIdentity, seqraFetch, validCertificatePin } from "./seqraRequest";

const configStorageKey = "seqra.lanSync.config";
const expectedService = "seqra-lan-server";
const fallbackModules = ["内容生产", "客户交付", "运营管理", "效率工具", "其他"];
const priorities: TaskPriority[] = ["高", "中", "低"];
const statuses: TaskStatus[] = ["待开始", "规划中", "推进中", "已完成"];
const noteColors: NoteColor[] = ["paper", "sage", "sky", "lavender", "peach", "wheat"];

interface ApiResponse<T> {
  ok: boolean;
  data?: T;
  count?: number;
  modules?: ServerModuleDTO[];
  daily_task_placements?: ServerDailyPlacementDTO[];
  error?: { code?: string; message?: string };
}

interface ServerTaskDTO {
  id: string;
  title?: string;
  description?: string | null;
  module?: string | null;
  status?: string | null;
  priority?: string | null;
  note_color?: string | null;
  noteColor?: string | null;
  owner_id?: string | null;
  owner_name?: string | null;
  owner?: string | null;
  project_id?: string | null;
  start_date?: string | null;
  start?: string | null;
  due_date?: string | null;
  end?: string | null;
  created_at?: string | null;
  updated_at?: string | null;
  deleted_at?: string | null;
  deletedAt?: string | null;
  version?: number;
  last_modified_by?: string | null;
  sync_status?: string | null;
  sort_order?: number;
  order?: number;
}

interface ServerModuleDTO {
  id?: string;
  name: string;
  sort_order?: number | null;
  created_at?: string | null;
  updated_at?: string | null;
  deleted_at?: string | null;
}

interface ServerDailyPlacementDTO {
  id: string;
  date: string;
  task_id: string;
  sort_order?: number | null;
  created_at?: string | null;
  updated_at?: string | null;
  deleted_at?: string | null;
}

interface SyncPushItemDTO {
  id?: string | null;
  status?: string | null;
  version?: number | null;
  reason?: string | null;
  clientVersion?: number | null;
  serverVersion?: number | null;
  task?: ServerTaskDTO | null;
}

interface SyncPushResponse {
  accepted?: SyncPushItemDTO[];
  rejected?: SyncPushItemDTO[];
}

interface PairingResponse {
  pairingCode?: string;
  serverURL?: string;
  qrPayload?: string;
  expiresAt?: string;
}

export const lanSyncService = {
  readConfig(): LanSyncConfig {
    const saved = window.localStorage.getItem(configStorageKey);
    if (!saved) return { host: "", port: "3101" };
    try {
      const parsed = JSON.parse(saved) as Partial<LanSyncConfig>;
      return {
        host: typeof parsed.host === "string" ? parsed.host : "",
        port: typeof parsed.port === "string" ? parsed.port : "3101",
        certificateSHA256: typeof parsed.certificateSHA256 === "string" ? parsed.certificateSHA256 : undefined,
        deviceId: typeof parsed.deviceId === "string" && parsed.deviceId ? parsed.deviceId : undefined,
      };
    } catch {
      return { host: "", port: "3101" };
    }
  },

  saveConfig(config: LanSyncConfig): LanSyncConfig {
    const normalized = normalizeConfig(config);
    const stored: LanSyncConfig = normalized;
    window.localStorage.setItem(configStorageKey, JSON.stringify(stored));
    return stored;
  },

  async checkHealth(config: LanSyncConfig): Promise<LanSyncHealth> {
    const baseUrl = buildBaseUrl(config);
    const health = await requestJson<LanSyncHealth>(`${baseUrl}/health`, undefined, config.deviceId, config.certificateSHA256);
    if (!health.ok) throw new Error("健康检查响应 ok 不为 true");
    if (health.service !== expectedService) {
      throw new Error(`服务不匹配: ${health.service}`);
    }
    if (!health.protocol || !Number.isInteger(health.protocol.minimum) || !Number.isInteger(health.protocol.maximum) || health.protocol.minimum > 5 || health.protocol.maximum < 5) throw new Error("服务器同步协议不兼容，请更新至当前桌面版");
    return health;
  },

  async pullPlannerData(config: LanSyncConfig): Promise<LanSyncPullResult> {
    const baseUrl = buildBaseUrl(config);
    const response = await requestJson<ApiResponse<ServerTaskDTO[]>>(`${baseUrl}/api/v1/tasks?includeDeleted=1`, undefined, config.deviceId, config.certificateSHA256);
    if (!response.ok || !Array.isArray(response.data)) {
      throw new Error(response.error?.message ?? "任务响应结构不匹配");
    }
    const tasks = response.data.map(toPlannerTask);
    const dailyPlacements = response.daily_task_placements
      ? response.daily_task_placements.map(toDailyTaskPlacement)
      : undefined;
    const moduleRecords = (response.modules ?? [])
      .map(toPlannerModule)
      .filter((module): module is PlannerModule => module !== null);
    const remoteModules = moduleRecords
      .filter((module) => !module.deletedAt)
      .map((module) => module.name);
    const modules = unique([...remoteModules, ...tasks.map((task) => task.module), ...fallbackModules]);
    return {
      data: { tasks, modules, moduleRecords },
      taskCount: tasks.filter((task) => !task.deletedAt).length,
      moduleCount: modules.length,
      dailyPlacements,
      dailyPlacementCount: dailyPlacements?.filter((placement) => !placement.deletedAt).length,
    };
  },

  async pushPlannerData(config: LanSyncConfig, data: PlannerData): Promise<LanSyncPushResult> {
    const baseUrl = buildBaseUrl(config);
    const deviceId = config.deviceId ?? (await getDeviceIdentity()).deviceId;
    const response = await requestJson<ApiResponse<SyncPushResponse>>(`${baseUrl}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        platform: "windows",
        deviceId,
        userId: "local_user",
        // Only locally pending work is eligible for this client push. Sending already
        // synced tasks would make the server advance versions without a user change.
        tasks: data.tasks.filter((task) => task.syncStatus === "syncing").map(toServerTask),
      }),
    }, config.deviceId, config.certificateSHA256);
    if (!response.ok || !response.data) {
      throw new Error(response.error?.message ?? "推送响应结构不匹配");
    }
    const acceptedItems = Array.isArray(response.data.accepted) ? response.data.accepted : [];
    const rejectedItems = Array.isArray(response.data.rejected) ? response.data.rejected : [];
    return {
      accepted: acceptedItems.length,
      rejected: rejectedItems.length,
      acceptedTasks: acceptedItems
        .map(toAcceptedPlannerTask)
        .filter((task): task is PlannerTask => task !== null),
      rejectedTasks: rejectedItems
        .map(toSyncRejectedTask)
        .filter((item): item is SyncRejectedTask => item !== null),
    };
  },

  async addDailyPlacement(config: LanSyncConfig, date: string, taskId: string): Promise<DailyTaskPlacement> {
    const baseUrl = buildBaseUrl(config);
    const response = await requestJson<ApiResponse<ServerDailyPlacementDTO>>(`${baseUrl}/api/v1/daily-task-placements`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ date, task_id: taskId }),
    }, config.deviceId, config.certificateSHA256);
    if (!response.ok || !response.data) {
      throw new Error(response.error?.message ?? "今日任务同步响应结构不匹配");
    }
    return toDailyTaskPlacement(response.data);
  },

  async removeDailyPlacement(config: LanSyncConfig, placementId: string): Promise<DailyTaskPlacement> {
    const baseUrl = buildBaseUrl(config);
    const response = await requestJson<ApiResponse<ServerDailyPlacementDTO>>(`${baseUrl}/api/v1/daily-task-placements/${encodeURIComponent(placementId)}`, {
      method: "DELETE",
    }, config.deviceId, config.certificateSHA256);
    if (!response.ok || !response.data) {
      throw new Error(response.error?.message ?? "今日任务移除同步响应结构不匹配");
    }
    return toDailyTaskPlacement(response.data);
  },

  async generatePairing(apiBaseUrl: string, serverUrl: string): Promise<LanPairingInfo> {
    const baseUrl = normalizeServerUrl(apiBaseUrl);
    const response = await requestJson<ApiResponse<PairingResponse>>(`${baseUrl}/api/v1/pairing/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ serverURL: serverUrl }),
    });
    const data = response.data;
    if (!response.ok || !data?.pairingCode || !data.qrPayload || !data.expiresAt) {
      throw new Error(response.error?.message ?? "生成配对码失败");
    }
    return {
      pairingCode: data.pairingCode,
      serverUrl: data.serverURL ?? baseUrl,
      qrPayload: data.qrPayload,
      expiresAt: data.expiresAt,
    };
  },

  /**
   * Pairs this desktop with a *remote* Seqra server (e.g. the macOS host):
   * submits the pairing code the remote showed plus this machine's P-256
   * public key, and returns the device id the remote assigned for signing.
   */
  async pairWithCode(config: LanSyncConfig, pairingCode: string, publicKey: string): Promise<{ deviceId: string }> {
    const baseUrl = buildBaseUrl(config);
    const response = await requestJson<ApiResponse<{ deviceId: string; serverURL?: string; pairedAt?: string }>>(
      `${baseUrl}/api/v1/pairing/verify`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          pairingCode: pairingCode.trim(),
          deviceName: "Windows 电脑",
          platform: "windows",
          publicKey,
          publicKeyFormat: "p256-raw",
        }),
      }, undefined, config.certificateSHA256,
    );
    if (!response.ok || !response.data?.deviceId) {
      throw new Error(response.error?.message ?? "配对失败");
    }
    return { deviceId: response.data.deviceId };
  },
};

function normalizeConfig(config: LanSyncConfig): LanSyncConfig {
  const url = new URL(buildSyncOrigin(config));
  const pin = config.certificateSHA256?.trim();
  if (pin && !validCertificatePin(pin)) throw new Error("证书指纹格式无效");
  return { host: `${url.protocol}//${url.hostname}`, port: url.port, certificateSHA256: pin || undefined, deviceId: config.deviceId };
}

const buildBaseUrl = buildSyncOrigin;

function normalizeServerUrl(value: string): string {
  try {
    const url = new URL(value);
    return url.origin;
  } catch {
    throw new Error("服务器地址无效");
  }
}

async function requestJson<T>(url: string, init?: RequestInit, deviceId?: string, certificateSHA256?: string): Promise<T> {
  const controller = new AbortController();
  const timer = window.setTimeout(() => controller.abort(), 7000);
  try {
    const response = await seqraFetch(url, { ...init, signal: controller.signal, deviceId, certificateSHA256 });
    const text = await response.text();
    const body = text ? JSON.parse(text) as T : ({} as T);
    if (!response.ok) {
      const message = getErrorMessage(body) || `HTTP ${response.status}`;
      throw new Error(message);
    }
    return body;
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw new Error("连接超时，请检查服务器状态");
    }
    if (error instanceof TypeError) {
      throw new Error("无法连接服务器，请检查地址和局域网连接");
    }
    throw error;
  } finally {
    window.clearTimeout(timer);
  }
}

function getErrorMessage(value: unknown): string {
  if (!value || typeof value !== "object") return "";
  const error = (value as { error?: { message?: unknown } }).error;
  return typeof error?.message === "string" ? error.message : "";
}

function toPlannerTask(task: ServerTaskDTO): PlannerTask {
  const start = normalizeDay(task.start_date ?? task.start);
  const end = normalizeDay(task.due_date ?? task.end) || start;
  return {
    id: task.id,
    title: task.title?.trim() || "未命名任务",
    module: task.module?.trim() || "其他",
    owner: task.owner_name?.trim() || task.owner?.trim() || "我",
    start,
    end: end < start ? start : end,
    order: typeof task.sort_order === "number" ? task.sort_order : (typeof task.order === "number" ? task.order : 0),
    priority: asPriority(task.priority),
    status: asStatus(task.status),
    noteColor: asNoteColor(task.note_color ?? task.noteColor),
    note: task.description ?? "",
    deletedAt: task.deleted_at ?? task.deletedAt ?? null,
    createdAt: task.created_at ?? null,
    updatedAt: task.updated_at ?? null,
    version: typeof task.version === "number" ? task.version : null,
    // Accepted server records are authoritative and already persisted as synced.
    syncStatus: "synced",
    lastModifiedBy: task.last_modified_by ?? null,
  };
}

function toAcceptedPlannerTask(item: SyncPushItemDTO): PlannerTask | null {
  if (!item.task) return null;
  return { ...toPlannerTask(item.task), syncStatus: "synced" };
}

function toSyncRejectedTask(item: SyncPushItemDTO): SyncRejectedTask | null {
  if (typeof item.id !== "string" || item.id.length === 0) return null;
  return {
    id: item.id,
    reason: typeof item.reason === "string" && item.reason ? item.reason : "同步被服务器拒绝",
    clientVersion: typeof item.clientVersion === "number" ? item.clientVersion : null,
    serverVersion: typeof item.serverVersion === "number" ? item.serverVersion : null,
  };
}

function toServerTask(task: PlannerTask): ServerTaskDTO {
  const version = task.syncStatus === "pending_create"
    ? (typeof task.version === "number" ? task.version : undefined)
    : Math.max((task.version ?? 1) - 1, 1);
  return {
    id: task.id,
    title: task.title,
    description: task.note,
    module: task.module,
    status: task.status,
    priority: task.priority,
    note_color: task.noteColor,
    owner_id: "local_user",
    owner_name: task.owner,
    project_id: null,
    start_date: task.start,
    due_date: task.end,
    created_at: task.createdAt ?? null,
    updated_at: task.updatedAt ?? null,
    deleted_at: task.deletedAt ?? null,
    version,
    last_modified_by: task.lastModifiedBy ?? "local_user",
    sync_status: task.syncStatus ?? "synced",
    sort_order: task.order,
  };
}

function toPlannerModule(module: ServerModuleDTO): PlannerModule | null {
  const name = module.name?.trim();
  if (!name) return null;
  return {
    id: module.id?.trim() || `module:${name}`,
    name,
    sortOrder: typeof module.sort_order === "number" ? module.sort_order : 0,
    createdAt: module.created_at ?? null,
    updatedAt: module.updated_at ?? null,
    deletedAt: module.deleted_at ?? null,
  };
}

function toDailyTaskPlacement(placement: ServerDailyPlacementDTO): DailyTaskPlacement {
  return {
    id: placement.id,
    date: placement.date,
    taskId: placement.task_id,
    sortOrder: typeof placement.sort_order === "number" ? placement.sort_order : 0,
    createdAt: placement.created_at ?? new Date().toISOString(),
    updatedAt: placement.updated_at ?? placement.created_at ?? new Date().toISOString(),
    deletedAt: placement.deleted_at ?? null,
  };
}

function normalizeDay(value: string | null | undefined): string {
  if (!value) return todayString();
  if (/^\d{4}-\d{2}-\d{2}$/.test(value)) return value;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return todayString();
  const year = date.getFullYear();
  const month = `${date.getMonth() + 1}`.padStart(2, "0");
  const day = `${date.getDate()}`.padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function todayString(): string {
  const date = new Date();
  const year = date.getFullYear();
  const month = `${date.getMonth() + 1}`.padStart(2, "0");
  const day = `${date.getDate()}`.padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function asPriority(value: string | null | undefined): TaskPriority {
  return priorities.includes(value as TaskPriority) ? value as TaskPriority : "中";
}

function asStatus(value: string | null | undefined): TaskStatus {
  return statuses.includes(value as TaskStatus) ? value as TaskStatus : "待开始";
}

function asNoteColor(value: string | null | undefined): NoteColor {
  return noteColors.includes(value as NoteColor) ? value as NoteColor : "paper";
}

function unique(values: string[]): string[] {
  return Array.from(new Set(values.map((value) => value.trim()).filter(Boolean)));
}
