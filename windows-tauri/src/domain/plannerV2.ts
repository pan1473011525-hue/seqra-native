/** Seqra 2.0 product contract. New Windows screens must import from here. */
import { invoke } from "@tauri-apps/api/core";
import type { NoteColor, TaskPriority, TaskStatus, TaskSyncStatus } from "../types";

export interface SyncMetadata { version: number; syncStatus: TaskSyncStatus; lastModifiedBy: string; }
export interface SpaceV2 extends SyncMetadata { id: string; name: string; description: string; color?: string | null; icon: string; createdAt: string; updatedAt: string; deletedAt?: string | null; }
export interface SpaceModuleV2 extends SyncMetadata { id: string; spaceId: string; name: string; sortOrder: number; createdAt: string; updatedAt: string; deletedAt?: string | null; }
export interface CycleV2 { id: string; spaceId: string; type: string; startDate: string; endDate: string; createdAt: string; updatedAt: string; }
export interface TaskV2 {
  id: string; title: string; note: string; status: TaskStatus; priority: TaskPriority; noteColor: NoteColor; owner: string;
  ownerId?: string | null;
  start: string; end: string; order: number; spaceId?: string | null; spaceModuleId?: string | null; cycleId?: string | null;
  parentTaskId?: string | null; stepOrder: number; createdAt: string; updatedAt: string; deletedAt?: string | null; purgedAt?: string | null;
  startedAt?: string | null; completedAt?: string | null;
  version: number; syncStatus: TaskSyncStatus; lastModifiedBy: string;
}
export interface PlannerV2Data { tasks: TaskV2[]; spaces: SpaceV2[]; spaceModules: SpaceModuleV2[]; cycles: CycleV2[]; }

export function validatePlannerV2(data: PlannerV2Data): void {
  const taskById = new Map(data.tasks.map(task => [task.id, task]));
  const branchById = new Map(data.spaceModules.filter(branch => !branch.deletedAt).map(branch => [branch.id, branch]));
  for (const task of data.tasks) {
    if (task.start > task.end) throw new Error(`任务 ${task.id} 的开始日期晚于截止日期`);
    if (task.spaceModuleId) {
      const branch = branchById.get(task.spaceModuleId);
      if (!branch || branch.spaceId !== task.spaceId) throw new Error(`任务 ${task.id} 的空间/分支归属无效`);
    }
    const parent = task.parentTaskId ? taskById.get(task.parentTaskId) : undefined;
    if (task.parentTaskId && !parent) throw new Error(`任务 ${task.id} 的父任务不存在`);
    if (parent?.parentTaskId) throw new Error(`任务 ${task.id} 超过一层 Step`);
    if (parent && ((parent.spaceId ?? null) !== (task.spaceId ?? null) || (parent.spaceModuleId ?? null) !== (task.spaceModuleId ?? null))) {
      throw new Error(`任务 ${task.id} 必须继承父任务的空间与分支`);
    }
  }
}

export const plannerV2Repository = {
  async load(): Promise<PlannerV2Data> { return invoke<PlannerV2Data>("load_planner_v2_data"); },
  async save(data: PlannerV2Data): Promise<void> { validatePlannerV2(data); await invoke("save_planner_v2_data", { data }); },
};
