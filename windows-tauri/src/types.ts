export type ViewMode = "周" | "月" | "季度" | "全览";
export type QuickView = "当前周期" | "未完成" | "已完成" | "回收站";
export type TaskPriority = "高" | "中" | "低";
export type TaskStatus = "待开始" | "规划中" | "推进中" | "已完成";
export type NoteColor = "paper" | "sage" | "sky" | "lavender" | "peach" | "wheat";
export type DensityMode = "overview" | "default";
export type ThemeMode = "system" | "light" | "dark";
export type WorkspaceMode = "planner" | "daily" | "summary";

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
}

export interface PlannerData {
  tasks: PlannerTask[];
  modules: string[];
}

export interface PlannerRepository {
  loadPlannerData(): Promise<PlannerData>;
  savePlannerData(data: PlannerData): Promise<void>;
}

export interface BackupInfo {
  file_name: string;
  path: string;
  file_size: number;
  created_at: string;
}
