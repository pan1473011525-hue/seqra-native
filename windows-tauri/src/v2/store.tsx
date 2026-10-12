import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react";
import type { ReactNode } from "react";
import { invoke } from "@tauri-apps/api/core";
import { plannerV2Repository, type PlannerV2Data, type SpaceModuleV2, type SpaceV2, type SyncMetadata, type TaskV2 } from "../domain/plannerV2";
import { lanSyncV2, type DailyPlacementV2, type LanSyncConflict } from "../services/lanSyncV2";
import { lanSyncService } from "../services/lanSyncService";
import type { LanSyncConfig, NoteColor, TaskPriority, TaskStatus } from "../types";
import type { CycleMode } from "./dates";
import { addDays, todayStr } from "./dates";
import { applyTheme, loadThemeSetting, saveThemeSetting, type ThemeSetting } from "./theme";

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
  updateSpaceAppearance: (spaceId: string, patch: { color?: string | null; icon?: string }) => Promise<void>;
  updateSpaceDescription: (spaceId: string, description: string) => Promise<void>;
  deleteSpace: (space: SpaceV2) => Promise<void>;
  createBranch: (spaceId: string, name: string) => Promise<void>;
  renameBranch: (branch: SpaceModuleV2, name: string) => Promise<void>;
  deleteBranch: (branch: SpaceModuleV2) => Promise<void>;
  assignTasksToBranch: (taskIds: string[], spaceId: string, branchId: string) => Promise<void>;
  defaultOwner: string;
  setDefaultOwner: (owner: string) => void;
  theme: ThemeSetting;
  setTheme: (theme: ThemeSetting) => void;
  lanConfig: LanSyncConfig;
  saveLanConfig: (config: LanSyncConfig) => void;
  syncPull: () => Promise<void>;
  syncPush: () => Promise<void>;
  undo: () => Promise<void>;
  redo: () => Promise<void>;
  canUndo: boolean;
  canRedo: boolean;
  acceptRemoteConflict: (conflict: LanSyncConflict) => Promise<void>;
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
    syncStatus: kind === "create" ? "pending_create" : kind === "delete" ? "pending_delete" : "pending_update",
  };
}
function stampEntity<T extends SyncMetadata>(entity: T, kind: "create" | "update" | "delete"): T {
  return {
    ...entity,
    version: entity.version ?? 0,
    lastModifiedBy: "windows",
    syncStatus: kind === "create" ? "pending_create" : kind === "delete" ? "pending_delete" : "pending_update",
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
  const [undoStack, setUndoStack] = useState<PlannerV2Data[]>([]);
  const [redoStack, setRedoStack] = useState<PlannerV2Data[]>([]);

  const showToast = useCallback((message: string, kind: "success" | "error" = "success") => {
    setToast({ message, kind });
    if (toastTimer.current) clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToast(null), 3200);
  }, []);

  useEffect(() => { applyTheme(theme); saveThemeSetting(theme); }, [theme]);
  const setTheme = useCallback((next: ThemeSetting) => setThemeState(next), []);

  const commit = useCallback((change: (current: PlannerV2Data) => PlannerV2Data): Promise<boolean> => {
    const operation = writeQueue.current.then(async () => {
      const previous = dataRef.current;
      try {
        if (!dataLoaded.current) throw new Error("本机数据尚未读取，暂不能保存");
        const next = change(previous);
        await plannerV2Repository.save(next);
        dataRef.current = next;
        setData(next);
        setUndoStack(stack => [...stack.slice(-(undoLimit - 1)), previous]);
        setRedoStack([]);
        return true;
      } catch (err) {
        showToast(`保存失败: ${err instanceof Error ? err.message : String(err)}`, "error");
        return false;
      }
    });
    writeQueue.current = operation;
    return operation;
  }, [showToast]);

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
      setUndoStack([]); setRedoStack([]);
      setLoaded(true);
      // One automatic daily backup per day (both databases) when enabled.
      if (window.localStorage.getItem("seqra.v2.autoBackup") !== "false") {
        invoke("run_daily_backup_if_needed", { retention: Number(window.localStorage.getItem("seqra.v2.backupRetention")) || 14 }).catch(() => undefined);
      }
    } catch (err) {
      showToast(`数据加载失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }, [showToast]);

  useEffect(() => { void load(); }, [load]);

  // Daily focus placements, loaded lazily per date.
  useEffect(() => {
    if (focusByDate[todayDate]) return;
    invoke<string[]>("load_daily_focus_v2", { date: todayDate })
      .then(ids => setFocusByDate(current => ({ ...current, [todayDate]: ids })))
      .catch(() => setFocusByDate(current => ({ ...current, [todayDate]: [] })));
  }, [todayDate, focusByDate]);

  const focusIds = focusByDate[todayDate] ?? [];
  const isFocus = useCallback((taskId: string) => focusIds.includes(taskId), [focusIds]);
  const toggleFocus = useCallback((taskId: string) => {
    const current = focusByDate[todayDate] ?? [];
    const next = current.includes(taskId) ? current.filter(id => id !== taskId) : [...current, taskId];
    invoke("save_daily_focus_v2", { date: todayDate, taskIds: next }).then(() => setFocusByDate(prev => ({ ...prev, [todayDate]: next }))).catch(err => {
      showToast(`保存今日重点失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    });
  }, [focusByDate, todayDate, showToast]);

  const inheritFocus = useCallback(async () => {
    const date = todayDate;
    try {
      const [source, current] = await Promise.all([
        invoke<string[]>("load_daily_focus_v2", { date: addDays(date, -1) }),
        invoke<string[]>("load_daily_focus_v2", { date }),
      ]);
      const eligible = source.filter(id => data.tasks.some(t => t.id === id && !t.deletedAt && !t.parentTaskId && t.status !== "已完成"));
      const extra = eligible.filter(id => !current.includes(id));
      if (!extra.length) { showToast(eligible.length ? "前一天的重点任务已全部继承" : "前一天没有可继承的未完成重点"); return; }
      const next = [...current, ...extra];
      await invoke("save_daily_focus_v2", { date, taskIds: next });
      setFocusByDate(prev => ({ ...prev, [date]: next }));
      showToast(`已继承前一天的 ${extra.length} 项重点任务`);
    } catch (err) { showToast(`继承失败: ${String(err)}`, "error"); }
  }, [todayDate, data.tasks, showToast]);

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
    const patch = Object.fromEntries(Object.entries(task).filter(([key, value]) => value !== base?.[key as keyof TaskV2]));
    return commit(current => {
      const latest = current.tasks.find(t => t.id === task.id);
      if (!latest) throw new Error("任务已不存在，请刷新后重试");
      const next = stamp(clampDates({ ...latest, ...patch }), "update");
      return { ...current, tasks: current.tasks.map(t => t.id === next.id ? next : t.parentTaskId === next.id
        ? stamp({ ...t, spaceId: next.spaceId, spaceModuleId: next.spaceModuleId }, "update") : t) };
    });
  }, [data.tasks, commit]);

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
    if (await commit(current => ({ ...current, tasks: current.tasks.map(t => t.id === task.id || (t.parentTaskId === task.id && t.deletedAt === task.deletedAt) ? stamp({ ...t, deletedAt: null, purgedAt: null }, "update") : t) }))) showToast("任务已恢复");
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
    const siblings = data.tasks.filter(t => t.parentTaskId === parent.id);
    const step = stamp<TaskV2>({
      id: crypto.randomUUID(), title: trimmed, note: "", status: "待开始", priority: parent.priority,
      noteColor: "paper", owner: parent.owner, start: parent.start, end: parent.end,
      order: 0, spaceId: parent.spaceId ?? null, spaceModuleId: parent.spaceModuleId ?? null, cycleId: parent.cycleId ?? null,
      parentTaskId: parent.id, stepOrder: Math.max(0, ...siblings.map(s => s.stepOrder)) + 10,
      createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null, version: 0, syncStatus: "pending_create", lastModifiedBy: "windows",
    }, "create");
    return commit(current => ({ ...current, tasks: [...current.tasks, step] }));
  }, [data, commit]);

  const reorderSteps = useCallback(async (parentId: string, sourceId: string, targetId: string) => {
    await commit(current => {
      const steps = current.tasks.filter(t => t.parentTaskId === parentId && !t.deletedAt).sort((a,b) => a.stepOrder - b.stepOrder);
      const source = steps.find(t => t.id === sourceId);
      if (!source || !steps.some(t => t.id === targetId)) return current;
      const ordered = steps.filter(t => t.id !== sourceId);
      ordered.splice(ordered.findIndex(t => t.id === targetId), 0, source);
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
    if (!trimmed) return;
    const siblings = data.spaceModules.filter(b => b.spaceId === spaceId && !b.deletedAt);
    const branch: SpaceModuleV2 = { id: crypto.randomUUID(), spaceId, name: trimmed, sortOrder: Math.max(0, ...siblings.map(b => b.sortOrder)) + 10, createdAt: nowIso(), updatedAt: nowIso(), deletedAt: null, version: 0, syncStatus: "pending_create", lastModifiedBy: "windows" };
    await commit(current => ({ ...current, spaceModules: [...current.spaceModules, branch] }));
  }, [data, commit]);

  const renameBranch = useCallback(async (branch: SpaceModuleV2, name: string) => {
    const trimmed = name.trim();
    if (!trimmed || trimmed === branch.name) return;
    await commit(current => ({ ...current, spaceModules: current.spaceModules.map(b => b.id === branch.id ? stampEntity({ ...b, name: trimmed, updatedAt: nowIso() }, "update") : b) }));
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
    await commit(current => ({
      ...current,
      tasks: current.tasks.map(t => (ids.has(t.id) || (t.parentTaskId && ids.has(t.parentTaskId))) ? stamp({ ...t, spaceId, spaceModuleId: branchId }, "update") : t),
    }));
  }, [data, commit]);

  const saveLanConfig = useCallback((config: LanSyncConfig) => { setLanConfig(lanSyncService.saveConfig(config)); }, []);

  // ── Undo / redo (session stack, mirrors macOS PlannerStore, cap 20) ──
  const canUndo = undoStack.length > 0;
  const canRedo = redoStack.length > 0;
  const undo = useCallback(async () => {
    const previous = undoStack[undoStack.length - 1];
    if (!previous) return;
    try {
      await writeQueue.current;
      await plannerV2Repository.save(previous);
      setUndoStack(undoStack.slice(0, -1));
      setRedoStack([...redoStack, dataRef.current]);
      dataRef.current = previous;
      setData(previous);
    } catch (err) {
      showToast(`撤销失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }, [undoStack, redoStack, data, showToast]);
  const redo = useCallback(async () => {
    const next = redoStack[redoStack.length - 1];
    if (!next) return;
    try {
      await writeQueue.current;
      await plannerV2Repository.save(next);
      setRedoStack(redoStack.slice(0, -1));
      setUndoStack([...undoStack, dataRef.current]);
      dataRef.current = next;
      setData(next);
    } catch (err) {
      showToast(`重做失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }, [undoStack, redoStack, data, showToast]);

  const syncPull = useCallback(async () => {
    setSyncing(true);
    try {
      const remote = await lanSyncV2.pull(lanConfig);
      const result = lanSyncV2.merge(data, remote.data);
      await plannerV2Repository.save(result.data);
      dataRef.current = result.data;
      setData(result.data);
      setSyncConflicts(result.conflicts);
      if (remote.placements.length) {
        setFocusByDate(current => ({ ...current, ...placementsToFocus(remote.placements) }));
        await invoke("replace_daily_focus_from_sync", { rows: remote.placements }).catch(() => undefined);
      }
      setLastSyncAt(nowIso());
      if (result.conflicts.length > 0) showToast(`已拉取数据，${result.conflicts.length} 项本地修改待处理`, "error");
      else showToast(`已拉取 ${remote.data.tasks.length} 项任务、${remote.data.spaces.length} 个空间`);
    } catch (err) {
      showToast(`LAN 拉取失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setSyncing(false); }
  }, [data, lanConfig, showToast]);

  const acceptRemoteConflict = useCallback(async (conflict: LanSyncConflict) => {
    if (!conflict.remote || !conflict.id) return;
    const next = conflict.entity === "task"
      ? { ...data, tasks: data.tasks.map(task => task.id === conflict.id ? conflict.remote as TaskV2 : task) }
      : conflict.entity === "space"
        ? { ...data, spaces: data.spaces.map(space => space.id === conflict.id ? conflict.remote as SpaceV2 : space) }
        : { ...data, spaceModules: data.spaceModules.map(branch => branch.id === conflict.id ? conflict.remote as SpaceModuleV2 : branch) };
    if (await commit(() => next)) {
      setSyncConflicts(current => current.filter(item => !(item.entity === conflict.entity && item.id === conflict.id)));
      showToast("已采用服务端版本");
    }
  }, [data, commit, showToast]);

  const syncPush = useCallback(async () => {
    setSyncing(true);
    try {
      const result = await lanSyncV2.push(lanConfig, data, focusByDate);
      await plannerV2Repository.save(result.data);
      dataRef.current = result.data;
      setData(result.data);
      setSyncConflicts(result.conflicts);
      setLastSyncAt(nowIso());
      if (result.conflicts.length > 0) showToast(`推送完成，${result.conflicts.length} 项冲突待处理`, "error");
      else showToast("推送完成");
    } catch (err) {
      showToast(`LAN 推送失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setSyncing(false); }
  }, [data, lanConfig, focusByDate, showToast]);

  const value: AppContextValue = {
    data, loaded, route, navigate, selectedTaskId, selectTask, selectedSpaceId, selectSpace,
    spaceViewMode, setSpaceViewMode, cycleMode, setCycleMode, cycleAnchor, setCycleAnchor,
    todayDate, setTodayDate, focusIds, isFocus, toggleFocus, inheritFocus, toast, showToast,
    spaceIndex, spaceById, branchById, branchesOf, executionTasks, stepsOf,
    createTask, updateTask, toggleTaskDone, softDeleteTask, restoreTask, hardDeleteTask, emptyTrash,
    addStep, reorderSteps, toggleStepDone, deleteStep,
    createSpace, renameSpace, updateSpaceAppearance, updateSpaceDescription, deleteSpace, createBranch, renameBranch, deleteBranch, assignTasksToBranch,
    defaultOwner, setDefaultOwner, theme, setTheme, lanConfig, saveLanConfig,
    syncPull, syncPush, undo, redo, canUndo, canRedo, acceptRemoteConflict, syncConflicts, syncing, lastSyncAt, reload: load,
  };
  return <AppContext.Provider value={value}>{children}</AppContext.Provider>;
}

export function useApp(): AppContextValue {
  const ctx = useContext(AppContext);
  if (!ctx) throw new Error("useApp must be used within AppProvider");
  return ctx;
}
