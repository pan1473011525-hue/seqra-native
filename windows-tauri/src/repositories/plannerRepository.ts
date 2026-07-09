import { mockPlannerRepository } from "../data/mockPlannerRepository";
import type { DailyTaskPlacement, PlannerData, PlannerRepository } from "../types";

const storageKey = "xiaoma-planner.windows.local-data.v1";
const dailyBoardFallbackKey = "seqra.dailyBoard.taskIdsByDate";

// ── Tauri SQLite backend ─────────────────────────────

class TauriPlannerRepository implements PlannerRepository {
  private isTauri = typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;

  async loadPlannerData(): Promise<PlannerData> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<PlannerData>("load_planner_data");
      } catch (err) {
        console.error("[TauriRepo] load failed, falling back to localStorage:", err);
        return localStorageFallback.loadPlannerData();
      }
    }
    return localStorageFallback.loadPlannerData();
  }

  async savePlannerData(data: PlannerData): Promise<void> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("save_planner_data", { data });
        return;
      } catch (err) {
        console.error("[TauriRepo] save failed, falling back to localStorage:", err);
      }
    }
    await localStorageFallback.savePlannerData(data);
  }

  async loadDailyPlacements(date: string): Promise<DailyTaskPlacement[]> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<DailyTaskPlacement[]>("load_daily_placements", { date });
      } catch (err) {
        console.error("[TauriRepo] load daily placements failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.loadDailyPlacements(date);
  }

  async addDailyPlacement(date: string, taskId: string): Promise<DailyTaskPlacement> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<DailyTaskPlacement>("add_daily_placement", { date, taskId });
      } catch (err) {
        console.error("[TauriRepo] add daily placement failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.addDailyPlacement(date, taskId);
  }

  async removeDailyPlacement(date: string, taskId: string): Promise<void> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("remove_daily_placement", { date, taskId });
        return;
      } catch (err) {
        console.error("[TauriRepo] remove daily placement failed, falling back to localStorage:", err);
      }
    }
    await localStorageFallback.removeDailyPlacement(date, taskId);
  }

  async reorderDailyPlacements(date: string, taskIds: string[]): Promise<void> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("reorder_daily_placements", { date, orderedTaskIds: taskIds });
        return;
      } catch (err) {
        console.error("[TauriRepo] reorder daily placements failed, falling back to localStorage:", err);
      }
    }
    await localStorageFallback.reorderDailyPlacements(date, taskIds);
  }
}

// ── localStorage fallback (browser dev) ───────────────

class LocalPlannerRepository implements PlannerRepository {
  async loadPlannerData(): Promise<PlannerData> {
    const saved = window.localStorage.getItem(storageKey);
    if (!saved) {
      const seed = await mockPlannerRepository.loadPlannerData();
      await this.savePlannerData(seed);
      return seed;
    }
    try {
      return JSON.parse(saved) as PlannerData;
    } catch {
      const seed = await mockPlannerRepository.loadPlannerData();
      await this.savePlannerData(seed);
      return seed;
    }
  }

  async savePlannerData(data: PlannerData): Promise<void> {
    window.localStorage.setItem(storageKey, JSON.stringify(data));
  }

  async loadDailyPlacements(date: string): Promise<DailyTaskPlacement[]> {
    const ids = this.readDailyIds()[date] ?? [];
    return ids.map((taskId, index) => this.makePlacement(date, taskId, index));
  }

  async addDailyPlacement(date: string, taskId: string): Promise<DailyTaskPlacement> {
    const byDate = this.readDailyIds();
    const ids = byDate[date] ?? [];
    if (!ids.includes(taskId)) {
      byDate[date] = [...ids, taskId];
      this.writeDailyIds(byDate);
    }
    const index = (byDate[date] ?? []).indexOf(taskId);
    return this.makePlacement(date, taskId, Math.max(index, 0));
  }

  async removeDailyPlacement(date: string, taskId: string): Promise<void> {
    const byDate = this.readDailyIds();
    byDate[date] = (byDate[date] ?? []).filter((id) => id !== taskId);
    this.writeDailyIds(byDate);
  }

  async reorderDailyPlacements(date: string, taskIds: string[]): Promise<void> {
    const byDate = this.readDailyIds();
    byDate[date] = taskIds;
    this.writeDailyIds(byDate);
  }

  private readDailyIds(): Record<string, string[]> {
    const saved = window.localStorage.getItem(dailyBoardFallbackKey);
    if (!saved) return {};
    try {
      const parsed = JSON.parse(saved) as unknown;
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return {};
      return Object.fromEntries(Object.entries(parsed).map(([date, ids]) => [
        date,
        Array.isArray(ids) ? ids.filter((id): id is string => typeof id === "string") : [],
      ]));
    } catch {
      return {};
    }
  }

  private writeDailyIds(byDate: Record<string, string[]>): void {
    window.localStorage.setItem(dailyBoardFallbackKey, JSON.stringify(byDate));
  }

  private makePlacement(date: string, taskId: string, index: number): DailyTaskPlacement {
    const timestamp = new Date().toISOString();
    return {
      id: `${date}:${taskId}`,
      taskId,
      date,
      sortOrder: (index + 1) * 10,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
  }
}

const localStorageFallback = new LocalPlannerRepository();

export const plannerRepository: PlannerRepository = new TauriPlannerRepository();
