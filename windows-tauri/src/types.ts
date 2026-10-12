export type ViewMode = "周" | "月" | "季度" | "全览";
export type QuickView = "当前周期" | "未完成" | "已完成" | "回收站";
export type TaskPriority = "高" | "中" | "低";
export type TaskStatus = "待开始" | "规划中" | "推进中" | "已完成";
export type NoteColor = "paper" | "sage" | "sky" | "lavender" | "peach" | "wheat";
export type DensityMode = "overview" | "default";
export type ThemeMode = "system" | "light" | "dark";
export type WorkspaceMode = "planner" | "daily" | "summary" | "canvas";
export type CanvasItemType = "text" | "image";
export type CanvasTextAlignment = "left" | "center" | "right";
export type TaskSyncStatus =
  | "synced"
  | "pending_create"
  | "pending_update"
  | "pending_delete"
  | "syncing"
  | "failed"
  | "conflict";

export type DailyBoardSelections = Record<string, string[]>;

export interface PlannerTask {
  id: string;
  title: string;
  module: string;
  owner: string;
  start: string;
  end: string;
  order: number;
  priority: TaskPriority;
  status: TaskStatus;
  noteColor: NoteColor;
  note: string;
  deletedAt?: string | null;
  createdAt?: string | null;
  updatedAt?: string | null;
  version?: number | null;
  syncStatus?: TaskSyncStatus | null;
  lastModifiedBy?: string | null;
}

export interface PlannerModule {
  id: string;
  name: string;
  sortOrder: number;
  createdAt?: string | null;
  updatedAt?: string | null;
  deletedAt?: string | null;
}

export interface PlannerData {
  tasks: PlannerTask[];
  modules: string[];
  moduleRecords?: PlannerModule[];
}

export interface PlannerRepository {
  loadPlannerData(): Promise<PlannerData>;
  savePlannerData(data: PlannerData): Promise<void>;
  loadDailyPlacements(date: string): Promise<DailyTaskPlacement[]>;
  addDailyPlacement(date: string, taskId: string): Promise<DailyTaskPlacement>;
  removeDailyPlacement(date: string, taskId: string): Promise<void>;
  reorderDailyPlacements(date: string, taskIds: string[]): Promise<void>;
  replaceDailyPlacementsFromSync(placements: DailyTaskPlacement[]): Promise<void>;
  upsertDailyPlacements(placements: DailyTaskPlacement[]): Promise<void>;
  loadTaskCanvasItems(taskId: string): Promise<TaskCanvasItem[]>;
  addTaskCanvasTextItem(taskId: string, textContent: string, x: number, y: number): Promise<TaskCanvasItem>;
  addTaskCanvasImageItem(taskId: string, imagePath: string, x: number, y: number): Promise<TaskCanvasItem>;
  updateTaskCanvasItem(item: TaskCanvasItem): Promise<TaskCanvasItem>;
  deleteTaskCanvasItem(id: string): Promise<void>;
  importCanvasImage(sourcePath: string): Promise<string>;
}

export interface DailyTaskPlacement {
  id: string;
  taskId: string;
  date: string;
  sortOrder: number;
  createdAt: string;
  updatedAt: string;
  deletedAt?: string | null;
}

export interface TaskCanvasItem {
  id: string;
  taskId: string;
  itemType: CanvasItemType;
  textContent?: string | null;
  imagePath?: string | null;
  x: number;
  y: number;
  width: number;
  height: number;
  zIndex: number;
  rotation: number;
  textFontSize: number;
  textColor: string;
  textBold: boolean;
  textItalic: boolean;
  textAlignment: CanvasTextAlignment;
  groupId?: string | null;
  createdAt: string;
  updatedAt: string;
  deletedAt?: string | null;
}

export interface BackupInfo {
  file_name: string;
  path: string;
  file_size: number;
  created_at: string;
}

export interface LanSyncConfig {
  host: string;
  port: string;
  /** Device id assigned by the paired remote server (set after pairing). */
  deviceId?: string;
  /** SHA-256 of the trusted server certificate, from its pairing QR payload. */
  certificateSHA256?: string;
}

export interface LocalNetworkInfo {
  interfaceName: string;
  interfaceType: "wifi" | "ethernet";
  address: string;
  port: number;
  resolvedServerUrl: string;
}

export interface LocalLanServerStatus {
  running: boolean;
  port: number;
  message: string;
}

export interface LanPairingInfo {
  pairingCode: string;
  serverUrl: string;
  qrPayload: string;
  expiresAt: string;
}

export interface LanSyncHealth {
  ok: boolean;
  service?: string;
  version?: string;
  syncGuardVersion?: string;
  serverId?: string | null;
  schemaVersion?: string | null;
  time?: string;
  protocol?: { minimum: number; maximum: number; capabilities?: string[] };
}

export interface LanSyncPullResult {
  data: PlannerData;
  taskCount: number;
  moduleCount: number;
  dailyPlacements?: DailyTaskPlacement[];
  dailyPlacementCount?: number;
}

export interface LanSyncPushResult {
  accepted: number;
  rejected: number;
  acceptedTasks: PlannerTask[];
  rejectedTasks: SyncRejectedTask[];
}

export interface SyncRejectedTask {
  id: string;
  reason: string;
  clientVersion?: number | null;
  serverVersion?: number | null;
}

export interface TaskSyncConflict {
  id: string;
  localTask: PlannerTask;
  serverTask: PlannerTask | null;
  serverVersion?: number | null;
}

export interface SyncOverview {
  lastSyncTime: string | null;
  lastSyncResult: string | null;
  lastSyncCount: number;
  pendingCount: number;
  failedCount: number;
  conflictCount: number;
}
