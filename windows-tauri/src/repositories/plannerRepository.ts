import { mockPlannerRepository } from "../data/mockPlannerRepository";
import type { PlannerData, PlannerRepository } from "../types";

const storageKey = "xiaoma-planner.windows.local-data.v1";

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
}

const localStorageFallback = new LocalPlannerRepository();

export const plannerRepository: PlannerRepository = new TauriPlannerRepository();
