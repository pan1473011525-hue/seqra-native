import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react";
import type { ReactNode } from "react";
import { invoke } from "@tauri-apps/api/core";
import { plannerV2Repository, type PlannerV2Data, type SpaceModuleV2, type SpaceV2, type SyncMetadata, type TaskV2 } from "../domain/plannerV2";
import { lanSyncV2, syncFocusMutations, normalizeSyncRelations, type DailyPlacementV2, type LanSyncConflict } from "../services/lanSyncV2";
import { lanSyncService } from "../services/lanSyncService";
import type { LanSyncConfig, NoteColor, TaskPriority, TaskStatus } from "../types";
import type { CycleMode } from "./dates";
import { addDays, todayStr } from "./dates";
import { applyTheme, loadThemeSetting, saveThemeSetting, type ThemeSetting } from "./theme";
import { advanceTask, applyHistory, progressUpdate } from "../domain/taskProgress";
import { ConfirmDialog } from "./ui";

export type Route = "today" | "cycle" | "task" | "space" | "data" | "trash" | "settings";
export type SpaceViewMode = "canvas" | "list";

export interface Toast { message: string; kind: "success" | "error"; }

interface AppContextValue {
  data: PlannerV2Data;
  loaded: boolean;
  route: Route;
  navigate: (route: Route) => void;
  selectedTaskId: string | null;
  selectTask: (id: string | null) => void;
  selectedSpaceId: string | null;
  selectSpace: (id: string | null) => void;
  spaceViewMode: SpaceViewMode;
  setSpaceViewMode: (mode: SpaceViewMode) => void;
  cycleMode: CycleMode;
  setCycleMode: (mode: CycleMode) => void;
  cycleAnchor: string;
  setCycleAnchor: (day: string) => void;
  todayDate: string;
  setTodayDate: (day: string) => void;
  focusIds: string[];
  isFocus: (taskId: string) => boolean;
  toggleFocus: (taskId: string) => void;
  inheritFocus: () => Promise<void>;
  reorderFocus: (taskIds: string[]) => Promise<boolean>;
  toast: Toast | null;
  showToast: (message: string, kind?: "success" | "error") => void;
  spaceIndex: (id: string | null | undefined) => number;
  spaceById: (id: string | null | undefined) => SpaceV2 | undefined;
  branchById: (id: string | null | undefined) => SpaceModuleV2 | undefined;
  branchesOf: (spaceId: string) => SpaceModuleV2[];
  executionTasks: TaskV2[];
  stepsOf: (taskId: string) => TaskV2[];
  createTask: (draft: TaskDraft) => Promise<boolean>;
  updateTask: (task: TaskV2) => Promise<boolean>;
  toggleTaskDone: (task: TaskV2) => Promise<void>;
  followsProgress: (id: string) => boolean;
  setFollowsProgress: (id: string, enabled: boolean) => Promise<void>;
  softDeleteTask: (task: TaskV2) => Promise<void>;
  restoreTask: (task: TaskV2) => Promise<void>;
  hardDeleteTask: (task: TaskV2) => Promise<void>;
  emptyTrash: () => Promise<void>;
  addStep: (parent: TaskV2, title: string) => Promise<boolean>;
  reorderSteps: (parentId: string, sourceId: string, targetId: string) => Promise<void>;
  toggleStepDone: (step: TaskV2) => Promise<void>;
  deleteStep: (step: TaskV2) => Promise<void>;
  createSpace: (name: string, description: string, color?: string, icon?: string) => Promise<SpaceV2 | null>;
  renameSpace: (space: SpaceV2, name: string) => Promise<void>;
  updateSpace: (spaceId: string, patch: {name: string; description: string; color?: string | null; icon: string}) => Promise<boolean>;
  updateSpaceAppearance: (spaceId: string, patch: { color?: string | null; icon?: string }) => Promise<void>;
  updateSpaceDescription: (spaceId: string, description: string) => Promise<void>;
  deleteSpace: (space: SpaceV2) => Promise<void>;
  createBranch: (spaceId: string, name: string) => Promise<boolean>;
  renameBranch: (branch: SpaceModuleV2, name: string) => Promise<boolean>;
  deleteBranch: (branch: SpaceModuleV2) => Promise<void>;
  assignTasksToBranch: (taskIds: string[], spaceId: string, branchId: string) => Promise<boolean>;
  defaultOwner: string;
  setDefaultOwner: (owner: string) => void;
  theme: ThemeSetting;
  setTheme: (theme: ThemeSetting) => void;
  lanConfig: LanSyncConfig;
  saveLanConfig: (config: LanSyncConfig) => void;
  syncPull: () => Promise<void>;
  syncLocalServer: () => Promise<void>;
  restoreBackup: (path: string) => Promise<void>;
  createBackup: (retention: number) => Promise<void>;
  syncPush: () => Promise<void>;
  undo: () => Promise<void>;
  redo: () => Promise<void>;
  canUndo: boolean;
  canRedo: boolean;
  acceptRemoteConflict: (conflict: LanSyncConflict) => Promise<void>;
  keepLocalConflict: (conflict: LanSyncConflict) => Promise<void>;
  syncConflicts: LanSyncConflict[];
  syncing: boolean;
  lastSyncAt: string | null;
  reload: () => Promise<void>;
}

export interface TaskDraft {
  title: string; note: string; status: TaskStatus; priority: TaskPriority; owner: string;
  start: string; end: string; spaceId: string | null; spaceModuleId: string | null; noteColor?: NoteColor;
}

const AppContext = createContext<AppContextValue | null>(null);
const ownerStorageKey = "seqra.v2.defaultOwner";
const spaceViewStorageKey = "seqra.v2.spaceViewMode";
const trashRetentionDays = 15;

const emptyData: PlannerV2Data = { tasks: [], spaces: [], spaceModules: [], cycles: [] };
const undoLimit = 20;
const manualStatusKey = "seqra.v2.manualStatusIDs";
interface HistoryEntry { before: PlannerV2Data; after: PlannerV2Data; manualBefore: string[]; manualAfter: string[]; }
function readManualStatus(): Set<string> {
  try { const ids: unknown = JSON.parse(localStorage.getItem(manualStatusKey) || "[]"); return new Set(Array.isArray(ids) ? ids.filter(id => typeof id === "string") : []); }
  catch { return new Set(); }
}

function nowIso(): string { return new Date().toISOString(); }

/** Groups synced daily placements into { date: [taskIds] }, dropping tombstones. */
function placementsToFocus(placements: DailyPlacementV2[]): Record<string, string[]> {
  const result: Record<string, string[]> = {};
  for (const placement of placements) {
    if (placement.deletedAt) continue;
    (result[placement.date] ??= []).push(placement.taskId);
  }
  return result;
}

function stamp<T extends TaskV2>(task: T, kind: "create" | "update" | "delete"): T {
  return {
    ...task,
    updatedAt: nowIso(),
    // `version` is the last server version, not a local revision. The server
    // compares this value before it increments its own version on acceptance.
    version: task.version ?? 0,
    lastModifiedBy: "windows",
    syncStatus: kind === "delete" ? "pending_delete" : kind === "create" || task.version === 0 ? "pending_create" : "pending_update",
  };
}
function stampEntity<T extends SyncMetadata>(entity: T, kind: "create" | "update" | "delete"): T {
  return {
    ...entity,
    version: entity.version ?? 0,
    lastModifiedBy: "windows",
    syncStatus: kind === "delete" ? "pending_delete" : kind === "create" || entity.version === 0 ? "pending_create" : "pending_update",
  };
}
function clampDates<T extends { start: string; end: string }>(task: T): T {
  return task.end < task.start ? { ...task, end: task.start } : task;
}

export function AppProvider({ children }: { children: ReactNode }) {
  const [data, setData] = useState<PlannerV2Data>(emptyData);
  const dataRef = useRef(data);
  const dataLoaded = useRef(false);
  const writeQueue = useRef<Promise<unknown>>(Promise.resolve());
  const [loaded, setLoaded] = useState(false);
  const [route, setRoute] = useState<Route>("today");
  const [selectedTaskId, setSelectedTaskId] = useState<string | null>(null);
  const [selectedSpaceId, setSelectedSpaceId] = useState<string | null>(null);
  const [spaceViewMode, setSpaceViewModeState] = useState<SpaceViewMode>(() => (window.localStorage.getItem(spaceViewStorageKey) as SpaceViewMode) || "canvas");
  const [cycleMode, setCycleMode] = useState<CycleMode>("week");
  const [cycleAnchor, setCycleAnchor] = useState(todayStr());
  const [todayDate, setTodayDate] = useState(todayStr());
  const [focusByDate, setFocusByDate] = useState<Record<string, string[]>>({});
  const [toast, setToast] = useState<Toast | null>(null);
  const toastTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const [defaultOwner, setDefaultOwnerState] = useState(() => window.localStorage.getItem(ownerStorageKey) || "我");
  const [theme, setThemeState] = useState<ThemeSetting>(loadThemeSetting);
  const [lanConfig, setLanConfig] = useState<LanSyncConfig>(() => lanSyncService.readConfig());
  const [syncConflicts, setSyncConflicts] = useState<LanSyncConflict[]>([]);
  const [syncing, setSyncing] = useState(false);
  const [lastSyncAt, setLastSyncAt] = useState<string | null>(null);
  const [undoStack, setUndoStack] = useState<HistoryEntry[]>([]);
  const [redoStack, setRedoStack] = useState<HistoryEntry[]>([]);
  const undoRef = useRef<HistoryEntry[]>([]), redoRef = useRef<HistoryEntry[]>([]);
  const [manualStatus, setManualStatus] = useState(readManualStatus);
  const manualRef = useRef(manualStatus);
  const syncBusy = useRef(false);
  const lastBackgroundConflict = useRef("");
  const [completion, setCompletion] = useState<{ task: TaskV2; count: number; resolve: (ok: boolean) => void } | null>(null);
  const persistManual = useCallback((next: Set<string>) => {
    manualRef.current = next; setManualStatus(next);
    try { localStorage.setItem(manualStatusKey, JSON.stringify([...next])); }
    catch { setToast({ message: "任务已保存，但本机进度偏好未能保存；重新打开后请检查跟随设置", kind: "error" }); }
  }, []);

  const showToast = useCallback((message: string, kind: "success" | "error" = "success") => {
    setToast({ message, kind });
    if (toastTimer.current) clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToast(null), 3200);
  }, []);

  useEffect(() => { applyTheme(theme); saveThemeSetting(theme); }, [theme]);
  const setTheme = useCallback((next: ThemeSetting) => setThemeState(next), []);

  const commit = useCallback((change: (current: PlannerV2Data, manual: Set<string>) => PlannerV2Data, stampTasks = true): Promise<boolean> => {
    const operation = writeQueue.current.then(async () => {
      const previous = dataRef.current;
      try {
        if (!dataLoaded.current) throw new Error("本机数据尚未读取，暂不能保存");
        const manualBefore = [...manualRef.current], manual = new Set(manualBefore);
        const changed = change(previous, manual);
        const next = { ...changed, tasks: changed.tasks.map(task => stampTasks && task !== previous.tasks.find(t => t.id === task.id)
          ? stamp(task, task.deletedAt ? "delete" : !previous.tasks.some(t => t.id === task.id) ? "create" : "update") : task) };
        await plannerV2Repository.save(next);
        persistManual(manual);
        dataRef.current = next;
        setData(next);
        undoRef.current = [...undoRef.current.slice(-(undoLimit - 1)), { before: previous, after: next, manualBefore, manualAfter: [...manual] }];
        redoRef.current = []; setUndoStack(undoRef.current); setRedoStack([]);
        return true;
      } catch (err) {
        showToast(`保存失败: ${err instanceof Error ? err.message : String(err)}`, "error");
        return false;
      }
    });
    writeQueue.current = operation;
    return operation;
  }, [showToast, persistManual]);

  const load = useCallback(async () => {
    try {
      const remote = await plannerV2Repository.load();
      // Keep accepted tombstones locally: the LAN protocol uses them to prevent
      // a pulled snapshot from resurrecting a deleted task.
      const cutoff = Date.now() - trashRetentionDays * 86400000;
      const expired = remote.tasks.filter(task => task.deletedAt && !task.purgedAt && Date.parse(task.deletedAt) <= cutoff);
      const cleaned = expired.length ? { ...remote, tasks: remote.tasks.map(task => expired.some(item => item.id === task.id) ? { ...task, purgedAt: nowIso() } : task) } : remote;
      if (expired.length) await plannerV2Repository.save(cleaned);
      dataLoaded.current = true;
      dataRef.current = cleaned;
      setData(cleaned);
      setFocusByDate({});
      undoRef.current = []; redoRef.current = []; setUndoStack([]); setRedoStack([]);
      setLoaded(true);
      // One automatic daily backup per day (both databases) when enabled.
      if (window.localStorage.getItem("seqra.v2.autoBackup") !== "false") {
        invoke("run_daily_backup_if_needed", { retention: Number(window.localStorage.getItem("seqra.v2.backupRetention")) || 14 }).catch(() => undefined);
      }
    } catch (err) {
      showToast(`数据加载失败: ${err instanceof Error ? err.message : String(err)}`, "error");
      throw err;
    }
  }, [showToast]);

  useEffect(() => { void load().catch(() => undefined); }, [load]);

  // All local writes, including focus and sync, share one queue.
  const enqueue = useCallback(<T,>(operation: () => Promise<T>): Promise<T> => {
    const pending = writeQueue.current.then(operation);
    writeQueue.current = pending.catch(() => undefined);
    return pending;
  }, []);
  useEffect(() => {
    if (focusByDate[todayDate]) return;
    let cancelled = false;
    void enqueue(async () => {
      const ids = await invoke<string[]>("load_daily_focus_v2", { date: todayDate });
      if (!cancelled) setFocusByDate(current => ({ ...current, [todayDate]: ids }));
    }).catch(error => showToast(`读取今日重点失败: ${String(error)}`, "error"));
    return () => { cancelled = true; };
  }, [todayDate, focusByDate, enqueue, showToast]);

  const focusIds = focusByDate[todayDate] ?? [];
  const isFocus = useCallback((taskId: string) => focusIds.includes(taskId), [focusIds]);
  const toggleFocus = useCallback((taskId: string) => {
    const date = todayDate;
    void enqueue(async () => {
      if (!dataLoaded.current) throw new Error("本机数据尚未读取");
      const current = await invoke<string[]>("load_daily_focus_v2", { date });
      const next = current.includes(taskId) ? current.filter(id => id !== taskId) : [...current, taskId];
      await invoke("save_daily_focus_v2", { date, taskIds: next });
      setFocusByDate(prev => ({ ...prev, [date]: next }));
    }).catch(err => showToast(`保存今日重点失败: ${String(err)}`, "error"));
  }, [todayDate, enqueue, showToast]);

  const inheritFocus = useCallback(async () => {
    const date = todayDate;
    try {
      await enqueue(async () => {
        const [source, current] = await Promise.all([
          invoke<string[]>("load_daily_focus_v2", { date: addDays(date, -1) }),
          invoke<string[]>("load_daily_focus_v2", { date }),
        ]);
        const eligible = source.filter(id => dataRef.current.tasks.some(t => t.id === id && !t.deletedAt && !t.parentTaskId && t.status !== "已完成"));
        const extra = eligible.filter(id => !current.includes(id));
        if (!extra.length) { showToast(eligible.length ? "前一天的重点任务已全部继承" : "前一天没有可继承的未完成重点"); return; }
        const next = [...current, ...extra];
        await invoke("save_daily_focus_v2", { date, taskIds: next });
        setFocusByDate(prev => ({ ...prev, [date]: next }));
        showToast(`已继承前一天的 ${extra.length} 项重点任务`);
      });
    } catch (err) { showToast(`继承失败: ${String(err)}`, "error"); }
  }, [todayDate, enqueue, showToast]);

  const reorderFocus = useCallback(async (ids: string[]) => {
    const date = todayDate;
    try { return await enqueue(async () => {
      const current = await invoke<string[]>("load_daily_focus_v2", {date});
      const next = [...new Set([...ids.filter(id => current.includes(id)), ...current])];
      await invoke("save_daily_focus_v2", {date,taskIds:next});
      setFocusByDate(previous => ({...previous,[date]:next}));return true;
    }); } catch(error) {showToast(`重点排序失败: ${String(error)}`,"error");return false;}
  },[todayDate,enqueue,showToast]);

  const navigate = useCallback((next: Route) => { setRoute(next); setSelectedTaskId(null); }, []);
  const selectTask = useCallback((id: string | null) => setSelectedTaskId(id), []);
  const selectSpace = useCallback((id: string | null) => { setSelectedSpaceId(id); if (id) setRoute("space"); setSelectedTaskId(null); }, []);
  const setSpaceViewMode = useCallback((mode: SpaceViewMode) => { setSpaceViewModeState(mode); window.localStorage.setItem(spaceViewStorageKey, mode); }, []);
  const setDefaultOwner = useCallback((owner: string) => { setDefaultOwnerState(owner); window.localStorage.setItem(ownerStorageKey, owner); }, []);

  const activeSpaces = useMemo(() => data.spaces.filter(s => !s.deletedAt), [data.spaces]);
  const spaceIndex = useCallback((id: string | null | undefined) => activeSpaces.findIndex(s => s.id === id), [activeSpaces]);
  const spaceById = useCallback((id: string | null | undefined) => data.spaces.find(s => s.id === id && !s.deletedAt), [data.spaces]);
  const branchById = useCallback((id: string | null | undefined) => data.spaceModules.find(b => b.id === id && !b.deletedAt), [data.spaceModules]);
  const branchesOf = useCallback((spaceId: string) => data.spaceModules.filter(b => b.spaceId === spaceId && !b.deletedAt).sort((a, b) => a.sortOrder - b.sortOrder), [data.spaceModules]);
  const executionTasks = useMemo(() => data.tasks.filter(t => !t.deletedAt && !t.parentTaskId), [data.tasks]);
  const stepsOf = useCallback((taskId: string) => data.tasks.filter(t => t.parentTaskId === taskId && !t.deletedAt).sort((a, b) => a.stepOrder - b.stepOrder), [data.tasks]);

  const createTask = useCallback(async (draft: TaskDraft) => {
    const task = stamp(clampDates<TaskV2>({
      id: crypto.randomUUID(), title: draft.title.trim(), note: draft.note, status: draft.status,
      priority: draft.priority, noteColor: draft.noteColor ?? "paper", owner: draft.owner.trim() || defaultOwner,
      start: draft.start, end: draft.end, order: (data.tasks.length + 1) * 10,
      spaceId: draft.spaceId, spaceModuleId: draft.spaceModuleId, cycleId: null,
      parentTaskId: null, stepOrder: 0, createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null,
      version: 0, syncStatus: "pending_create", lastModifiedBy: "windows",
    }), "create");
    if (!task.title) return false;
    const saved = await commit(current => ({ ...current, tasks: [...current.tasks, task] }));
    if (saved) showToast("已创建任务");
    return saved;
  }, [data, commit, defaultOwner, showToast]);

  const updateTask = useCallback(async (task: TaskV2) => {
    const base = data.tasks.find(t => t.id === task.id);
    if (!task.parentTaskId && task.status === "已完成" && base?.status !== "已完成") {
      const count = dataRef.current.tasks.filter(child => child.parentTaskId === task.id && !child.deletedAt && child.status !== "已完成").length;
      if (count && !(await new Promise<boolean>(resolve => setCompletion({ task, count, resolve })))) return false;
    }
    const patch = Object.fromEntries(Object.entries(task).filter(([key, value]) => value !== base?.[key as keyof TaskV2]));
    return commit((current, manual) => progressUpdate(current, task.id, patch, manual, nowIso()));
  }, [data.tasks, commit]);

  const followsProgress = useCallback((id: string) => !manualStatus.has(id), [manualStatus]);
  const setFollowsProgress = useCallback(async (id: string, enabled: boolean) => {
    await commit((current, manual) => {
      if (enabled) manual.delete(id); else manual.add(id);
      const children = current.tasks.filter(task => task.parentTaskId === id && !task.deletedAt);
      const target = children.some(child => child.status === "推进中" || child.status === "已完成") ? "推进中" : "规划中";
      return { ...current, tasks: current.tasks.map(task => task.id === id && enabled
        ? advanceTask(task, children.length || task.note ? target : "待开始", manual) : task) };
    });
  }, [commit]);

  const toggleTaskDone = useCallback(async (task: TaskV2) => {
    await updateTask({ ...task, status: task.status === "已完成" ? "待开始" : "已完成" });
  }, [updateTask]);

  const softDeleteTask = useCallback(async (task: TaskV2) => {
    const now = nowIso();
    if (await commit(current => ({ ...current, tasks: current.tasks.map(t => t.id === task.id || (t.parentTaskId === task.id && !t.deletedAt) ? stamp({ ...t, deletedAt: now }, "delete") : t) }))) {
      if (selectedTaskId === task.id) setSelectedTaskId(null);
      showToast("任务已移入回收站");
    }
  }, [commit, selectedTaskId, showToast]);

  const restoreTask = useCallback(async (task: TaskV2) => {
    if (await commit(current => {
      const latest = current.tasks.find(t => t.id === task.id && !t.purgedAt);
      if (!latest) throw new Error("任务已被彻底删除，无法恢复");
      const parent = latest.parentTaskId ? current.tasks.find(t => t.id === latest.parentTaskId) : undefined;
      if (parent?.purgedAt) throw new Error("父任务已被彻底删除，无法恢复子任务");
      // Restore a deleted parent with its children so no active step is invisible.
      const rootId = parent?.deletedAt ? parent.id : latest.id;
      return { ...current, tasks: current.tasks.map(t => !t.purgedAt && (t.id === rootId || (t.parentTaskId === rootId && t.deletedAt))
        ? stamp({ ...t, deletedAt: null }, "update") : t) };
    })) showToast("任务已恢复");
  }, [commit, showToast]);

  const hardDeleteTask = useCallback(async (task: TaskV2) => {
    const now = nowIso();
    if (await commit(current => ({ ...current, tasks: current.tasks.map(t => t.id === task.id || t.parentTaskId === task.id ? { ...t, purgedAt: now } : t) }))) showToast("任务已从回收站彻底移除");
  }, [commit, showToast]);

  const emptyTrash = useCallback(async () => {
    const now = nowIso();
    if (await commit(current => ({ ...current, tasks: current.tasks.map(task => task.deletedAt ? { ...task, purgedAt: now } : task) }))) showToast("回收站已清空");
  }, [data, commit, showToast]);

  const addStep = useCallback(async (parent: TaskV2, title: string) => {
    const trimmed = title.trim();
    if (!trimmed) return false;
    return commit((current, manual) => {
      const latest = current.tasks.find(task => task.id === parent.id && !task.deletedAt && !task.parentTaskId);
      if (!latest) throw new Error("父任务已不存在");
      const siblings = current.tasks.filter(task => task.parentTaskId === parent.id);
      const step: TaskV2 = {
        id: crypto.randomUUID(), title: trimmed, note: "", status: "待开始", priority: latest.priority,
        noteColor: "paper", owner: latest.owner, start: latest.start, end: latest.end,
        order: 0, spaceId: latest.spaceId ?? null, spaceModuleId: latest.spaceModuleId ?? null, cycleId: latest.cycleId ?? null,
        parentTaskId: parent.id, stepOrder: Math.max(0, ...siblings.map(s => s.stepOrder)) + 10,
        createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null, version: 0, syncStatus: "pending_create", lastModifiedBy: "windows",
      };
      return { ...current, tasks: [...current.tasks.map(task => task.id === parent.id ? advanceTask(task, "规划中", manual) : task), step] };
    });
  }, [commit]);

  const reorderSteps = useCallback(async (parentId: string, sourceId: string, targetId: string) => {
    await commit(current => {
      const steps = current.tasks.filter(t => t.parentTaskId === parentId && !t.deletedAt).sort((a,b) => a.stepOrder - b.stepOrder);
      const source = steps.find(t => t.id === sourceId);
      if (!source || !steps.some(t => t.id === targetId)) return current;
      const ordered = steps.filter(t => t.id !== sourceId);
      ordered.splice(steps.findIndex(t => t.id === targetId), 0, source);
      const orders = new Map(ordered.map((t,i) => [t.id, (i+1)*10]));
      return { ...current, tasks: current.tasks.map(t => orders.has(t.id) ? stamp({ ...t, stepOrder: orders.get(t.id)! }, "update") : t) };
    });
  }, [commit]);

  const toggleStepDone = useCallback(async (step: TaskV2) => { await toggleTaskDone(step); }, [toggleTaskDone]);
  const deleteStep = useCallback(async (step: TaskV2) => {
    await commit(current => ({ ...current, tasks: current.tasks.map(task => task.id === step.id ? stamp({ ...task, deletedAt: nowIso() }, "delete") : task) }));
  }, [data, commit]);

  const createSpace = useCallback(async (name: string, description: string, color?: string, icon?: string): Promise<SpaceV2 | null> => {
    const trimmed = name.trim();
    if (!trimmed) return null;
    const space: SpaceV2 = { id: crypto.randomUUID(), name: trimmed, description, color: color ?? null, icon: icon ?? "folder", createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null, version: 0, syncStatus: "pending_create", lastModifiedBy: "windows" };
    if (await commit(current => ({ ...current, spaces: [...current.spaces, space] }))) { showToast(`已创建空间「${trimmed}」`); return space; }
    return null;
  }, [data, commit, showToast]);

  const renameSpace = useCallback(async (space: SpaceV2, name: string) => {
    const trimmed = name.trim();
    if (!trimmed || trimmed === space.name) return;
    await commit(current => ({ ...current, spaces: current.spaces.map(s => s.id === space.id ? stampEntity({ ...s, name: trimmed, updatedAt: nowIso() }, "update") : s) }));
  }, [data, commit]);

  const updateSpace = useCallback((spaceId: string, patch: {name:string;description:string;color?:string|null;icon:string}) => commit(current => {
    if (!patch.name.trim()) throw new Error("请输入空间名称");
    if (!current.spaces.some(space => space.id === spaceId && !space.deletedAt)) throw new Error("空间已不存在");
    return {...current,spaces:current.spaces.map(space => space.id === spaceId ? stampEntity({...space,...patch,name:patch.name.trim(),updatedAt:nowIso()},"update") : space)};
  }),[commit]);

  const updateSpaceAppearance = useCallback(async (spaceId: string, patch: { color?: string | null; icon?: string }) => {
    await commit(current => ({
      ...current,
      spaces: current.spaces.map(s => s.id === spaceId ? stampEntity({ ...s, ...patch, updatedAt: nowIso() }, "update") : s),
    }));
  }, [data, commit]);

  const updateSpaceDescription = useCallback(async (spaceId: string, description: string) => {
    await commit(current => ({ ...current, spaces: current.spaces.map(s => s.id === spaceId ? stampEntity({ ...s, description, updatedAt: nowIso() }, "update") : s) }));
  }, [data, commit]);

  const deleteSpace = useCallback(async (space: SpaceV2) => {    const now = nowIso();
    if (await commit(current => ({
      cycles: current.cycles,
      spaces: current.spaces.map(s => s.id === space.id ? stampEntity({ ...s, deletedAt: now, updatedAt: now }, "delete") : s),
      spaceModules: current.spaceModules.map(b => b.spaceId === space.id ? stampEntity({ ...b, deletedAt: now, updatedAt: now }, "delete") : b),
      tasks: current.tasks.map(t => t.spaceId === space.id ? stamp({ ...t, spaceId: null, spaceModuleId: null }, "update") : t),
    }))) {
      if (selectedSpaceId === space.id) setSelectedSpaceId(null);
      showToast("空间已删除，任务已转为暂不分类");
    }
  }, [data, commit, selectedSpaceId, showToast]);

  const createBranch = useCallback(async (spaceId: string, name: string) => {
    const trimmed = name.trim();
    if (!trimmed) return false;
    const siblings = data.spaceModules.filter(b => b.spaceId === spaceId && !b.deletedAt);
    const branch: SpaceModuleV2 = { id: crypto.randomUUID(), spaceId, name: trimmed, sortOrder: Math.max(0, ...siblings.map(b => b.sortOrder)) + 10, createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null, version: 0, syncStatus: "pending_create", lastModifiedBy: "windows" };
    return commit(current => ({ ...current, spaceModules: [...current.spaceModules, branch] }));
  }, [data, commit]);

  const renameBranch = useCallback(async (branch: SpaceModuleV2, name: string) => {
    const trimmed = name.trim();
    if (!trimmed) return false;
    if (trimmed === branch.name) return true;
    return commit(current => ({ ...current, spaceModules: current.spaceModules.map(b => b.id === branch.id ? stampEntity({ ...b, name: trimmed, updatedAt: nowIso() }, "update") : b) }));
  }, [data, commit]);

  const deleteBranch = useCallback(async (branch: SpaceModuleV2) => {
    const now = nowIso();
    if (await commit(current => ({
      ...current,
      spaceModules: current.spaceModules.map(b => b.id === branch.id ? stampEntity({ ...b, deletedAt: now, updatedAt: now }, "delete") : b),
      tasks: current.tasks.map(t => t.spaceModuleId === branch.id ? stamp({ ...t, spaceModuleId: null }, "update") : t),
    }))) showToast("分支已删除，任务已移入未分配分支");
  }, [data, commit, showToast]);

  const assignTasksToBranch = useCallback(async (taskIds: string[], spaceId: string, branchId: string) => {
    const ids = new Set(taskIds);
    return commit(current => ({
      ...current,
      tasks: current.tasks.map(t => (ids.has(t.id) || (t.parentTaskId && ids.has(t.parentTaskId))) ? stamp({ ...t, spaceId, spaceModuleId: branchId }, "update") : t),
    }));
  }, [data, commit]);

  const saveLanConfig = useCallback((config: LanSyncConfig) => { setLanConfig(lanSyncService.saveConfig(config)); }, []);

  // ── Undo / redo (session stack, mirrors macOS PlannerStore, cap 20) ──
  const canUndo = undoStack.length > 0;
  const canRedo = redoStack.length > 0;
  const travelHistory = useCallback(async (direction: "undo" | "redo") => {
    try {
      await enqueue(async () => {
        const stack = direction === "undo" ? undoRef : redoRef;
        const entry = stack.current[stack.current.length - 1];
        if (!entry) return;
        const next = applyHistory(dataRef.current, direction === "undo" ? entry.after : entry.before,
          direction === "undo" ? entry.before : entry.after, nowIso());
        await plannerV2Repository.save(next);
        dataRef.current = next; setData(next);
        // Restore only preferences touched by this operation.
        const from = new Set(direction === "undo" ? entry.manualAfter : entry.manualBefore);
        const to = new Set(direction === "undo" ? entry.manualBefore : entry.manualAfter);
        const manual = new Set(manualRef.current);
        for (const id of new Set([...from, ...to])) if (from.has(id) !== to.has(id)) { if (to.has(id)) manual.add(id); else manual.delete(id); }
        persistManual(manual);
        stack.current = stack.current.slice(0, -1);
        const other = direction === "undo" ? redoRef : undoRef;
        other.current = [...other.current, entry];
        setUndoStack(undoRef.current); setRedoStack(redoRef.current);
      });
    } catch (err) { showToast(`${direction === "undo" ? "撤销" : "重做"}失败: ${String(err)}`, "error"); }
  }, [enqueue, showToast, persistManual]);
  const undo = useCallback(() => travelHistory("undo"), [travelHistory]);
  const redo = useCallback(() => travelHistory("redo"), [travelHistory]);

  const synchronize = useCallback(async (push: boolean, config = lanConfig, silent = false, propagate = false) => {
    if (syncBusy.current) {
      if (propagate) throw new Error("同步正在进行，请完成后刷新配对信息");
      return;
    }
    syncBusy.current = true; setSyncing(true);
    try {
      await enqueue(async () => {
        if (!dataLoaded.current) throw new Error("本机数据尚未读取");
        const health = await lanSyncService.checkHealth(config);
        if (!health.serverId) throw new Error("服务器未提供稳定身份，请更新同步服务");
        const changedAuthority = await invoke<boolean>("prepare_sync_authority_v2", {serverId:health.serverId});
        if (changedAuthority) {
          // The native transaction atomically scopes revisions and pending focus to this server.
          const rebased = await plannerV2Repository.load();
          dataRef.current=rebased;setData(rebased);
          const initial = await lanSyncV2.pull(config);
          const merged = lanSyncV2.merge(rebased,initial.data);
          await plannerV2Repository.save(merged.data);
          dataRef.current=merged.data;setData(merged.data);setSyncConflicts(merged.conflicts);
        }
        let pushedConflicts: LanSyncConflict[] = [];
        if (push) {
          // Give the adapter its own snapshot; network reconciliation must never mutate React state.
          const result = await lanSyncV2.push(config, structuredClone(dataRef.current));
          await plannerV2Repository.save(result.data);
          dataRef.current = result.data; setData(result.data); setSyncConflicts(result.conflicts); pushedConflicts = result.conflicts;
          await syncFocusMutations(config);
        }
        const remote = await lanSyncV2.pull(config);
        const result = lanSyncV2.merge(dataRef.current, remote.data);
        await plannerV2Repository.save(result.data);
        const conflicts = [...new Map([...pushedConflicts, ...result.conflicts].map(c => [`${c.entity}:${c.id}`,c])).values()];
        dataRef.current = result.data; setData(result.data); setSyncConflicts(conflicts);
        await invoke("replace_daily_focus_from_sync", { rows: remote.placements });
        const placements = await invoke<DailyPlacementV2[]>("load_daily_focus_all_v2");
        const focus = placementsToFocus(placements);
        // Explicitly clear cached empty/tombstoned days after pull.
        setFocusByDate(previous => Object.fromEntries([...new Set([...Object.keys(previous), ...Object.keys(focus)])].map(date => [date, focus[date] ?? []])));
        setLastSyncAt(nowIso());
        const conflictSignature = JSON.stringify(conflicts.map(c => `${c.entity}:${c.id}:${c.serverVersion ?? ""}:${c.reason}`).sort());
        if (!silent || (conflicts.length && conflictSignature !== lastBackgroundConflict.current)) showToast(conflicts.length ? `同步完成，${conflicts.length} 项本地修改待处理` : "同步完成", conflicts.length ? "error" : "success");
        lastBackgroundConflict.current = conflictSignature;
      });
    } catch (err) { if (!silent) showToast(`同步失败: ${err instanceof Error ? err.message : String(err)}`, "error"); if (propagate) throw err; }
    finally { syncBusy.current = false; setSyncing(false); }
  }, [lanConfig, enqueue, showToast]);
  const syncPull = useCallback(() => synchronize(false), [synchronize]);
  const syncPush = useCallback(() => synchronize(true), [synchronize]);
  const syncLocalServer = useCallback(() => synchronize(true, { host: "http://127.0.0.1", port: "3100" }, false, true), [synchronize]);
  useEffect(() => {
    if (!loaded) return;
    let cancelled = false;
    const bridge = async () => {
      try {
        const status = await invoke<{ running: boolean }>("lan_server_status");
        if (!cancelled && status?.running && !lanConfig.deviceId) await synchronize(true, { host: "http://127.0.0.1", port: "3100" }, true);
      } catch { /* Service diagnostics remain in the sync settings. */ }
    };
    void bridge(); const timer = setInterval(() => void bridge(), 10000);
    return () => { cancelled = true; clearInterval(timer); };
  }, [loaded, synchronize, lanConfig.deviceId]);
  const restoreBackup = useCallback((path: string) => enqueue(async () => {
    await invoke("restore_v2_backup", { backupPath: path });
    await load();
  }), [enqueue, load]);
  const createBackup = useCallback((retention: number) => enqueue(async () => {
    await invoke("create_manual_backup", { retention });
  }), [enqueue]);
  const reload = useCallback(() => enqueue(load), [enqueue, load]);

  const resolveConflict = useCallback(async (conflict: LanSyncConflict, useRemote: boolean) => {
    if (!conflict.id || (useRemote && !conflict.remote)) return;
    if (await commit(current => {
      const collection = conflict.entity === "task" ? "tasks" : conflict.entity === "space" ? "spaces" : "spaceModules";
      const next = {...current, [collection]:current[collection].map(row => row.id !== conflict.id ? row : useRemote
        ? conflict.remote : {...row,version:conflict.serverVersion ?? row.version,updatedAt:nowIso(),syncStatus:row.deletedAt ? "pending_delete" : "pending_update",lastModifiedBy:"windows"})};
      return normalizeSyncRelations(next as PlannerV2Data);
    }, false)) {
      setSyncConflicts(current => current.filter(item => !(item.entity === conflict.entity && item.id === conflict.id)));
      showToast(useRemote ? "已采用服务端版本" : "已保留本机版本，下次推送提交");
    }
  }, [commit, showToast]);
  const acceptRemoteConflict = useCallback((conflict:LanSyncConflict) => resolveConflict(conflict,true),[resolveConflict]);
  const keepLocalConflict = useCallback((conflict:LanSyncConflict) => resolveConflict(conflict,false),[resolveConflict]);

  const value: AppContextValue = {
    data, loaded, route, navigate, selectedTaskId, selectTask, selectedSpaceId, selectSpace,
    spaceViewMode, setSpaceViewMode, cycleMode, setCycleMode, cycleAnchor, setCycleAnchor,
    todayDate, setTodayDate, focusIds, isFocus, toggleFocus, inheritFocus, reorderFocus, toast, showToast,
    spaceIndex, spaceById, branchById, branchesOf, executionTasks, stepsOf,
    createTask, updateTask, toggleTaskDone, followsProgress, setFollowsProgress, softDeleteTask, restoreTask, hardDeleteTask, emptyTrash,
    addStep, reorderSteps, toggleStepDone, deleteStep,
    createSpace, renameSpace, updateSpace, updateSpaceAppearance, updateSpaceDescription, deleteSpace, createBranch, renameBranch, deleteBranch, assignTasksToBranch,
    defaultOwner, setDefaultOwner, theme, setTheme, lanConfig, saveLanConfig,
    syncPull, syncPush, syncLocalServer, restoreBackup, createBackup, undo, redo, canUndo, canRedo, acceptRemoteConflict, keepLocalConflict, syncConflicts, syncing, lastSyncAt, reload,
  };
  return <AppContext.Provider value={value}>{children}{completion ? <ConfirmDialog title="确认完成任务"
    message={`「${completion.task.title}」还有 ${completion.count} 项子任务未完成，仍将主任务标记为已完成？`}
    confirmLabel="标记完成" onCancel={() => { completion.resolve(false); setCompletion(null); }}
    onConfirm={() => { completion.resolve(true); setCompletion(null); }} /> : null}</AppContext.Provider>;
}

export function useApp(): AppContextValue {
  const ctx = useContext(AppContext);
  if (!ctx) throw new Error("useApp must be used within AppProvider");
  return ctx;
}
