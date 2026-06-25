import { mockPlannerRepository } from "../data/mockPlannerRepository";
import type { PlannerData, PlannerRepository } from "../types";

// Legacy compatibility: keep the original localStorage key so existing Windows dev data stays visible.
const storageKey = "xiaoma-planner.windows.local-data.v1";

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

export const plannerRepository: PlannerRepository = new LocalPlannerRepository();
