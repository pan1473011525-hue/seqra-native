import { mockPlannerRepository } from "../data/mockPlannerRepository";
import type { CanvasItem, DailyTaskPlacement, PlannerData, PlannerRepository } from "../types";

const storageKey = "xiaoma-planner.windows.local-data.v1";
const dailyBoardFallbackKey = "seqra.dailyBoard.taskIdsByDate";
const canvasFallbackKey = "seqra.taskCanvas.items.v1";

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

  async loadCanvasItems(ownerTaskId: string): Promise<CanvasItem[]> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<CanvasItem[]>("load_task_canvas_items", { ownerTaskId });
      } catch (err) {
        console.error("[TauriRepo] load canvas items failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.loadCanvasItems(ownerTaskId);
  }

  async addCanvasItem(ownerTaskId: string, taskId: string): Promise<CanvasItem> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<CanvasItem>("add_task_canvas_item", { ownerTaskId, taskId });
      } catch (err) {
        console.error("[TauriRepo] add canvas item failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.addCanvasItem(ownerTaskId, taskId);
  }

  async updateCanvasItem(item: CanvasItem): Promise<CanvasItem> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<CanvasItem>("update_task_canvas_item", { item });
      } catch (err) {
        console.error("[TauriRepo] update canvas item failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.updateCanvasItem(item);
  }

  async removeCanvasItem(id: string): Promise<void> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("remove_task_canvas_item", { id });
        return;
      } catch (err) {
        console.error("[TauriRepo] remove canvas item failed, falling back to localStorage:", err);
      }
    }
    await localStorageFallback.removeCanvasItem(id);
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

  async loadCanvasItems(ownerTaskId: string): Promise<CanvasItem[]> {
    return this.readCanvasItems().filter((item) => item.ownerTaskId === ownerTaskId && !item.deletedAt);
  }

  async addCanvasItem(ownerTaskId: string, taskId: string): Promise<CanvasItem> {
    const items = this.readCanvasItems();
    const existing = items.find((item) => item.ownerTaskId === ownerTaskId && item.taskId === taskId && !item.deletedAt);
    if (existing) return existing;
    const timestamp = new Date().toISOString();
    const activeItems = items.filter((item) => item.ownerTaskId === ownerTaskId && !item.deletedAt);
    const activeCount = activeItems.length;
    const maxZ = Math.max(0, ...activeItems.map((item) => item.zIndex));
    const stagger = (activeCount % 8) * 28;
    const item: CanvasItem = {
      id: crypto.randomUUID(),
      ownerTaskId,
      taskId,
      x: 72 + stagger,
      y: 72 + stagger,
      width: 250,
      height: 148,
      rotation: 0,
      zIndex: maxZ + 10,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
    this.writeCanvasItems([...items, item]);
    return item;
  }

  async updateCanvasItem(item: CanvasItem): Promise<CanvasItem> {
    const timestamp = new Date().toISOString();
    const nextItem = { ...item, updatedAt: timestamp };
    const next = this.readCanvasItems().map((existing) => existing.id === item.id ? nextItem : existing);
    this.writeCanvasItems(next);
    return nextItem;
  }

  async removeCanvasItem(id: string): Promise<void> {
    const timestamp = new Date().toISOString();
    const next = this.readCanvasItems().map((item) => item.id === id ? { ...item, updatedAt: timestamp, deletedAt: timestamp } : item);
    this.writeCanvasItems(next);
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

  private readCanvasItems(): CanvasItem[] {
    const saved = window.localStorage.getItem(canvasFallbackKey);
    if (!saved) return [];
    try {
      const parsed = JSON.parse(saved) as unknown;
      return Array.isArray(parsed) ? parsed.filter(isCanvasItem).map((item) => ({
        ...item,
        ownerTaskId: item.ownerTaskId || item.taskId,
      })) : [];
    } catch {
      return [];
    }
  }

  private writeCanvasItems(items: CanvasItem[]): void {
    window.localStorage.setItem(canvasFallbackKey, JSON.stringify(items));
  }
}

function isCanvasItem(value: unknown): value is CanvasItem {
  if (!value || typeof value !== "object") return false;
  const item = value as Record<string, unknown>;
  return typeof item.id === "string"
    && (typeof item.ownerTaskId === "string" || typeof item.taskId === "string")
    && typeof item.taskId === "string"
    && typeof item.x === "number"
    && typeof item.y === "number"
    && typeof item.width === "number"
    && typeof item.height === "number"
    && typeof item.rotation === "number"
    && typeof item.zIndex === "number"
    && typeof item.createdAt === "string"
    && typeof item.updatedAt === "string";
}

const localStorageFallback = new LocalPlannerRepository();

export const plannerRepository: PlannerRepository = new TauriPlannerRepository();
