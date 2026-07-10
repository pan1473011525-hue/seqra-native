import { mockPlannerRepository } from "../data/mockPlannerRepository";
import type { DailyTaskPlacement, PlannerData, PlannerRepository, TaskCanvasItem } from "../types";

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

  async replaceDailyPlacementsFromSync(placements: DailyTaskPlacement[]): Promise<void> {
    if (this.isTauri) {
      const { invoke } = await import("@tauri-apps/api/core");
      await invoke("replace_daily_placements_from_sync", { placements });
      return;
    }
    await localStorageFallback.replaceDailyPlacementsFromSync(placements);
  }

  async upsertDailyPlacements(placements: DailyTaskPlacement[]): Promise<void> {
    if (this.isTauri) {
      const { invoke } = await import("@tauri-apps/api/core");
      await invoke("upsert_daily_placements", { placements });
      return;
    }
    await localStorageFallback.upsertDailyPlacements(placements);
  }

  async loadTaskCanvasItems(taskId: string): Promise<TaskCanvasItem[]> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<TaskCanvasItem[]>("load_task_canvas_items", { taskId });
      } catch (err) {
        console.error("[TauriRepo] load canvas items failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.loadTaskCanvasItems(taskId);
  }

  async addTaskCanvasTextItem(taskId: string, textContent: string, x: number, y: number): Promise<TaskCanvasItem> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<TaskCanvasItem>("add_task_canvas_text_item", { taskId, textContent, x, y });
      } catch (err) {
        console.error("[TauriRepo] add text canvas item failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.addTaskCanvasTextItem(taskId, textContent, x, y);
  }

  async addTaskCanvasImageItem(taskId: string, imagePath: string, x: number, y: number): Promise<TaskCanvasItem> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<TaskCanvasItem>("add_task_canvas_image_item", { taskId, imagePath, x, y });
      } catch (err) {
        console.error("[TauriRepo] add image canvas item failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.addTaskCanvasImageItem(taskId, imagePath, x, y);
  }

  async updateTaskCanvasItem(item: TaskCanvasItem): Promise<TaskCanvasItem> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        return await invoke<TaskCanvasItem>("update_task_canvas_item", { item });
      } catch (err) {
        console.error("[TauriRepo] update canvas item failed, falling back to localStorage:", err);
      }
    }
    return localStorageFallback.updateTaskCanvasItem(item);
  }

  async deleteTaskCanvasItem(id: string): Promise<void> {
    if (this.isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("remove_task_canvas_item", { id });
        return;
      } catch (err) {
        console.error("[TauriRepo] remove canvas item failed, falling back to localStorage:", err);
      }
    }
    await localStorageFallback.deleteTaskCanvasItem(id);
  }

  async importCanvasImage(sourcePath: string): Promise<string> {
    if (this.isTauri) {
      const { invoke } = await import("@tauri-apps/api/core");
      return await invoke<string>("import_canvas_image", { sourcePath });
    }
    return sourcePath;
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

  async replaceDailyPlacementsFromSync(placements: DailyTaskPlacement[]): Promise<void> {
    const active = placements.filter((placement) => !placement.deletedAt);
    const byDate: Record<string, string[]> = {};
    for (const placement of active.sort((a, b) => a.date.localeCompare(b.date) || a.sortOrder - b.sortOrder)) {
      byDate[placement.date] = [...(byDate[placement.date] ?? []), placement.taskId];
    }
    this.writeDailyIds(byDate);
  }

  async upsertDailyPlacements(placements: DailyTaskPlacement[]): Promise<void> {
    const byDate = this.readDailyIds();
    for (const placement of placements) {
      const ids = byDate[placement.date] ?? [];
      if (placement.deletedAt) {
        byDate[placement.date] = ids.filter((id) => id !== placement.taskId);
      } else if (!ids.includes(placement.taskId)) {
        byDate[placement.date] = [...ids, placement.taskId];
      }
    }
    this.writeDailyIds(byDate);
  }

  async loadTaskCanvasItems(taskId: string): Promise<TaskCanvasItem[]> {
    return this.readCanvasItems().filter((item) => item.taskId === taskId && !item.deletedAt);
  }

  async addTaskCanvasTextItem(taskId: string, textContent: string, x: number, y: number): Promise<TaskCanvasItem> {
    const timestamp = new Date().toISOString();
    const items = this.readCanvasItems();
    const activeItems = items.filter((item) => item.taskId === taskId && !item.deletedAt);
    const maxZ = Math.max(0, ...activeItems.map((item) => item.zIndex));
    const item: TaskCanvasItem = {
      id: crypto.randomUUID(),
      taskId,
      itemType: "text",
      textContent,
      imagePath: null,
      x,
      y,
      width: 260,
      height: 120,
      zIndex: maxZ + 10,
      rotation: 0,
      textFontSize: 17,
      textColor: "#1F1F1F",
      textBold: false,
      textItalic: false,
      textAlignment: "left",
      groupId: null,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
    this.writeCanvasItems([...items, item]);
    return item;
  }

  async addTaskCanvasImageItem(taskId: string, imagePath: string, x: number, y: number): Promise<TaskCanvasItem> {
    const timestamp = new Date().toISOString();
    const items = this.readCanvasItems();
    const activeItems = items.filter((item) => item.taskId === taskId && !item.deletedAt);
    const maxZ = Math.max(0, ...activeItems.map((item) => item.zIndex));
    const item: TaskCanvasItem = {
      id: crypto.randomUUID(),
      taskId,
      itemType: "image",
      textContent: null,
      imagePath,
      x,
      y,
      width: 280,
      height: 180,
      zIndex: maxZ + 10,
      rotation: 0,
      textFontSize: 17,
      textColor: "#1F1F1F",
      textBold: false,
      textItalic: false,
      textAlignment: "left",
      groupId: null,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
    this.writeCanvasItems([...items, item]);
    return item;
  }

  async updateTaskCanvasItem(item: TaskCanvasItem): Promise<TaskCanvasItem> {
    const timestamp = new Date().toISOString();
    const nextItem = { ...item, updatedAt: timestamp };
    const next = this.readCanvasItems().map((existing) => existing.id === item.id ? nextItem : existing);
    this.writeCanvasItems(next);
    return nextItem;
  }

  async deleteTaskCanvasItem(id: string): Promise<void> {
    const timestamp = new Date().toISOString();
    const next = this.readCanvasItems().map((item) => item.id === id ? { ...item, updatedAt: timestamp, deletedAt: timestamp } : item);
    this.writeCanvasItems(next);
  }

  async importCanvasImage(sourcePath: string): Promise<string> {
    return sourcePath;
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

  private readCanvasItems(): TaskCanvasItem[] {
    const saved = window.localStorage.getItem(canvasFallbackKey);
    if (!saved) return [];
    try {
      const parsed = JSON.parse(saved) as unknown;
      return Array.isArray(parsed) ? parsed.filter(isCanvasItem) : [];
    } catch {
      return [];
    }
  }

  private writeCanvasItems(items: TaskCanvasItem[]): void {
    window.localStorage.setItem(canvasFallbackKey, JSON.stringify(items));
  }
}

function isCanvasItem(value: unknown): value is TaskCanvasItem {
  if (!value || typeof value !== "object") return false;
  const item = value as Record<string, unknown>;
  return typeof item.id === "string"
    && typeof item.taskId === "string"
    && (item.itemType === "text" || item.itemType === "image")
    && typeof item.x === "number"
    && typeof item.y === "number"
    && typeof item.width === "number"
    && typeof item.height === "number"
    && typeof item.zIndex === "number"
    && typeof item.rotation === "number"
    && typeof item.textFontSize === "number"
    && typeof item.textColor === "string"
    && typeof item.textBold === "boolean"
    && typeof item.textItalic === "boolean"
    && (item.textAlignment === "left" || item.textAlignment === "center" || item.textAlignment === "right")
    && typeof item.createdAt === "string"
    && typeof item.updatedAt === "string";
}

const localStorageFallback = new LocalPlannerRepository();

export const plannerRepository: PlannerRepository = new TauriPlannerRepository();
