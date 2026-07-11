import { FormEvent, useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { ReactNode } from "react";
import {
  ArrowDown,
  ArrowUp,
  ArrowUpDown,
  CalendarDays,
  Check,
  ChevronLeft,
  ChevronRight,
  CirclePlus,
  ClipboardList,
  LayoutGrid,
  ListTodo,
  Moon,
  Plus,
  Search,
  Settings as SettingsIcon,
  Trash2,
  X,
} from "lucide-react";
import { plannerRepository } from "./repositories/plannerRepository";
import { lanSyncService } from "./services/lanSyncService";
import { DailyBoard } from "./components/DailyBoard";
import { SettingsPanel } from "./components/SettingsPanel";
import { SummaryBoard } from "./components/SummaryBoard";
import { TaskCanvas } from "./components/TaskCanvas";
import { TaskCard } from "./components/TaskCard";
import type { BackupInfo, DailyTaskPlacement, DensityMode, LanSyncConfig, LanSyncHealth, NoteColor, PlannerData, PlannerTask, QuickView, SyncOverview, SyncRejectedTask, TaskCanvasItem, TaskPriority, TaskStatus, TaskSyncConflict, ThemeMode, ViewMode, WorkspaceMode } from "./types";

const brandIconUrl = new URL("./assets/seqra-icon.png", import.meta.url).href;
const viewModes: ViewMode[] = ["周", "月", "季度", "全览"];
const quickViews = [
  { value: "当前周期", icon: LayoutGrid, label: "当前周期" },
  { value: "未完成", icon: IncompleteIcon, label: "未完成" },
  { value: "已完成", icon: Check, label: "已完成" },
] satisfies { value: QuickView; icon: (props: { size?: number }) => ReactNode; label: string }[];
const priorities: TaskPriority[] = ["高", "中", "低"];
const statuses: TaskStatus[] = ["待开始", "规划中", "推进中", "已完成"];
const noteColors: NoteColor[] = ["paper", "sage", "sky", "lavender", "peach", "wheat"];
const themeStorageKey = "seqra.themeMode";
const legacyDailyBoardStorageKey = "seqra.dailyBoard.taskIdsByDate";
const migratedDailyBoardStorageKey = "seqra.dailyBoard.taskIdsByDate.migrated";
const themeModeLabels: Record<ThemeMode, string> = {
  system: "跟随系统",
  light: "浅色模式",
  dark: "深色模式",
};
const themeModeValues: ThemeMode[] = ["system", "light", "dark"];

// ── Sort ──
type SortField = "default" | "priority" | "endDate" | "startDate" | "status" | "module" | "owner";
const sortFields: { value: SortField; label: string }[] = [
  { value: "default", label: "默认" },
  { value: "priority", label: "优先级" },
  { value: "endDate", label: "截止日期" },
  { value: "startDate", label: "开始日期" },
  { value: "status", label: "状态" },
  { value: "module", label: "模块" },
  { value: "owner", label: "负责人" },
];
const priorityWeight: Record<string, number> = { "高": 0, "中": 1, "低": 2 };
const statusWeight: Record<string, number> = { "待开始": 0, "规划中": 1, "推进中": 2, "已完成": 3 };

const emptyTask = (modules: string[], selectedDate: string): PlannerTask => ({
  id: crypto.randomUUID(),
  title: "",
  module: modules[0] ?? "其他",
  owner: "我",
  start: selectedDate,
  end: selectedDate,
  order: Date.now(),
  priority: "中",
  status: "待开始",
  noteColor: "paper",
  note: "",
  deletedAt: null,
  createdAt: null,
  updatedAt: null,
  version: null,
  syncStatus: null,
  lastModifiedBy: null,
});

async function tauriInvoke<T>(cmd: string, args?: Record<string, unknown>): Promise<T> {
  if (typeof window !== "undefined" && "__TAURI_INTERNALS__" in window) {
    const { invoke } = await import("@tauri-apps/api/core");
    return invoke<T>(cmd, args);
  }
  throw new Error("Tauri runtime not available");
}

export function App() {
  const [data, setData] = useState<PlannerData>({ tasks: [], modules: [] });
  const [viewMode, setViewMode] = useState<ViewMode>("周");
  const [quickView, setQuickView] = useState<QuickView>("当前周期");
  const [workspaceMode, setWorkspaceMode] = useState<WorkspaceMode>("planner");
  const [dailyPlacements, setDailyPlacements] = useState<DailyTaskPlacement[]>([]);
  const [canvasItems, setCanvasItems] = useState<TaskCanvasItem[]>([]);
  const [canvasOwnerTaskId, setCanvasOwnerTaskId] = useState<string | null>(null);
  const [density, setDensity] = useState<DensityMode>("default");
  const [themeMode, setThemeMode] = useState<ThemeMode>(() => readStoredThemeMode());
  const [systemTheme, setSystemTheme] = useState<"light" | "dark">(() => getSystemTheme());
  const [selectedModule, setSelectedModule] = useState("全部");
  const [search, setSearch] = useState("");
  const [selectedDate, setSelectedDate] = useState(todayString());
  const [editingTask, setEditingTask] = useState<PlannerTask | null>(null);
  const [draggingTaskID, setDraggingTaskID] = useState<string | null>(null);

  // ── Sort ──
  const [sortMode, setSortMode] = useState<SortField>("default");
  const [sortDir, setSortDir] = useState<"asc" | "desc">("asc");
  const [sortOpen, setSortOpen] = useState(false);

  // Toast
  const [toast, setToast] = useState<{ message: string; kind: "success" | "error" } | null>(null);
  const toastTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const dailyMigrationRan = useRef(false);
  const showToast = useCallback((message: string, kind: "success" | "error" = "success") => {
    setToast({ message, kind });
    if (toastTimer.current) clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToast(null), 3200);
  }, []);

  // Modals
  const [moduleModal, setModuleModal] = useState<{ kind: "add" } | { kind: "rename"; name: string } | { kind: "delete"; name: string } | null>(null);
  const [moduleMenu, setModuleMenu] = useState<{ name: string; x: number; y: number } | null>(null);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [backupList, setBackupList] = useState<BackupInfo[] | null>(null);
  const [syncActivity, setSyncActivity] = useState({
    lastSyncTime: null as string | null,
    lastSyncResult: null as string | null,
    lastSyncCount: 0,
  });
  const [syncConflicts, setSyncConflicts] = useState<TaskSyncConflict[]>([]);
  const effectiveTheme = themeMode === "system" ? systemTheme : themeMode;
  const today = todayString();

  const syncOverview = useMemo<SyncOverview>(() => {
    const pendingCount = data.tasks.filter((task) => isPendingSync(task.syncStatus)).length;
    const failedCount = data.tasks.filter((task) => task.syncStatus === "failed").length;
    const conflictCount = data.tasks.filter((task) => task.syncStatus === "conflict").length;
    return { ...syncActivity, pendingCount, failedCount, conflictCount };
  }, [data.tasks, syncActivity]);

  useEffect(() => {
    plannerRepository.loadPlannerData().then(setData).catch((error) => {
      showToast(`数据加载失败: ${error instanceof Error ? error.message : String(error)}`, "error");
    });
  }, [showToast]);

  useEffect(() => {
    const handleContextMenu = (event: MouseEvent) => {
      event.preventDefault();
    };
    window.addEventListener("contextmenu", handleContextMenu);
    return () => window.removeEventListener("contextmenu", handleContextMenu);
  }, []);

  useEffect(() => {
    const query = window.matchMedia?.("(prefers-color-scheme: dark)");
    if (!query) return;
    const updateSystemTheme = () => setSystemTheme(query.matches ? "dark" : "light");
    updateSystemTheme();
    query.addEventListener?.("change", updateSystemTheme);
    return () => query.removeEventListener?.("change", updateSystemTheme);
  }, []);

  useEffect(() => {
    window.localStorage?.setItem(themeStorageKey, themeMode);
  }, [themeMode]);

  useEffect(() => {
    document.body.classList.remove("theme-light", "theme-dark");
    document.body.classList.add(`theme-${effectiveTheme}`);
    document.body.dataset.themeMode = themeMode;
    return () => {
      document.body.classList.remove("theme-light", "theme-dark");
      delete document.body.dataset.themeMode;
    };
  }, [effectiveTheme, themeMode]);

  const changeThemeMode = useCallback((mode: ThemeMode) => {
    setThemeMode(mode);
    showToast(`已切换为${themeModeLabels[mode]}`, "success");
  }, [showToast]);

  const toggleTheme = useCallback(() => {
    changeThemeMode(effectiveTheme === "dark" ? "light" : "dark");
  }, [changeThemeMode, effectiveTheme]);

  async function commit(next: PlannerData): Promise<boolean> {
    try {
      await plannerRepository.savePlannerData(next);
      setData(next);
      return true;
    } catch (err) {
      showToast(`保存失败: ${err instanceof Error ? err.message : String(err)}`, "error");
      return false;
    }
  }

  // ── Import / Export (native dialog) ──
  async function handleExport() {
    try {
      const filename = `seqra-planner-${dateToLocalDateString(new Date()).replace(/-/g, "")}-${String(new Date().getHours()).padStart(2, "0")}${String(new Date().getMinutes()).padStart(2, "0")}${String(new Date().getSeconds()).padStart(2, "0")}.json`;
      const { save } = await import("@tauri-apps/plugin-dialog");
      const filePath = await save({
        defaultPath: filename,
        filters: [{ name: "JSON", extensions: ["json"] }],
      });
      if (!filePath) { showToast("已取消导出", "success"); return; }
      await tauriInvoke("export_planner_json_to_file", { path: filePath });
      showToast(`已导出到: ${filePath}`, "success");
    } catch (err) {
      showToast(`导出失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function handleImport() {
    try {
      const { open } = await import("@tauri-apps/plugin-dialog");
      const filePath = await open({
        filters: [{ name: "JSON", extensions: ["json"] }],
        multiple: false,
      });
      if (!filePath) { showToast("已取消导入", "success"); return; }
      const path = typeof filePath === "string" ? filePath : (filePath as { path: string }).path;
      await tauriInvoke("import_planner_json_from_file", { path });
      const next = await plannerRepository.loadPlannerData();
      setData(next);
      showToast("导入成功", "success");
    } catch (err) {
      showToast(`导入失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function handleCreateBackup(): Promise<BackupInfo | null> {
    try {
      const info = await tauriInvoke<BackupInfo>("create_manual_backup");
      showToast(`备份已创建: ${info.file_name}`, "success");
      return info;
    } catch (err) {
      showToast(`备份失败: ${err instanceof Error ? err.message : String(err)}`, "error");
      return null;
    }
  }

  async function loadBackups(): Promise<BackupInfo[] | null> {
    try {
      const list = await tauriInvoke<BackupInfo[]>("list_backups");
      return list;
    } catch (err) {
      showToast(`读取备份列表失败: ${err instanceof Error ? err.message : String(err)}`, "error");
      return null;
    }
  }

  async function handleListBackups() {
    const list = await loadBackups();
    if (list) {
      setBackupList(list);
    }
  }

  async function handleRestoreBackup(backup: BackupInfo): Promise<boolean> {
    try {
      await tauriInvoke<BackupInfo>("restore_sqlite_backup", { backupPath: backup.path });
      const next = await plannerRepository.loadPlannerData();
      setData(next);
      showToast("备份恢复成功", "success");
      return true;
    } catch (err) {
      showToast(`备份恢复失败：${err instanceof Error ? err.message : String(err)}`, "error");
      return false;
    }
  }

  // ── Module management (modal-based) ──
  async function handleModuleAdd(name: string) {
    const trimmed = name.trim();
    if (!trimmed) return;
    if (data.modules.includes(trimmed)) {
      showToast(`模块 "${trimmed}" 已存在`, "error");
      return;
    }
    if (!await commit({ ...data, modules: [...data.modules, trimmed] })) return;
    showToast(`已添加模块 "${trimmed}"`, "success");
    setModuleModal(null);
  }

  async function handleModuleRename(oldName: string, newName: string) {
    const trimmed = newName.trim();
    if (!trimmed || trimmed === oldName) return;
    if (data.modules.includes(trimmed)) {
      showToast(`模块 "${trimmed}" 已存在`, "error");
      return;
    }
    if (!await commit({
      modules: data.modules.map((m) => (m === oldName ? trimmed : m)),
      tasks: data.tasks.map((t) => (t.module === oldName ? markTaskForLocalChange({ ...t, module: trimmed }, "update") : t)),
    })) return;
    if (selectedModule === oldName) setSelectedModule(trimmed);
    showToast(`已重命名为 "${trimmed}"`, "success");
    setModuleModal(null);
  }

  async function handleModuleDelete(name: string) {
    const modules = unique(data.modules.filter((m) => m !== name).concat("其他"));
    if (!await commit({
      modules,
      tasks: data.tasks.map((t) => (t.module === name ? markTaskForLocalChange({ ...t, module: "其他" }, "update") : t)),
    })) return;
    if (selectedModule === name) setSelectedModule("全部");
    showToast(`已删除模块 "${name}"，任务移至"其他"`, "success");
    setModuleModal(null);
  }

  const weekDays = useMemo(() => makeWeekDays(selectedDate), [selectedDate]);
  const openPlanner = useCallback(() => {
    setWorkspaceMode("planner");
    setCanvasOwnerTaskId(null);
  }, []);

  const loadDailyPlacements = useCallback(async () => {
    try {
      setDailyPlacements(await plannerRepository.loadDailyPlacements(today));
    } catch (err) {
      showToast(`读取今日任务失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }, [showToast, today]);

  const loadCanvasItems = useCallback(async () => {
    try {
      if (!canvasOwnerTaskId) return;
      setCanvasItems(await plannerRepository.loadTaskCanvasItems(canvasOwnerTaskId));
    } catch (err) {
      showToast(`读取任务画布失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }, [canvasOwnerTaskId, showToast]);

  useEffect(() => {
    if (workspaceMode === "daily") {
      void loadDailyPlacements();
    }
  }, [loadDailyPlacements, workspaceMode]);

  useEffect(() => {
    if (workspaceMode === "canvas" && canvasOwnerTaskId) {
      void loadCanvasItems();
    }
  }, [canvasOwnerTaskId, loadCanvasItems, workspaceMode]);

  useEffect(() => {
    if (dailyMigrationRan.current || data.tasks.length === 0) return;
    dailyMigrationRan.current = true;
    void migrateLegacyDailySelections();
  }, [data.tasks.length]);

  const activeTasks = useMemo(() => data.tasks.filter((task) => !task.deletedAt), [data.tasks]);

  const usableModules = useMemo(() => {
    return unique([
      ...data.modules,
      ...activeTasks.map((task) => task.module),
      "其他",
    ]);
  }, [activeTasks, data.modules]);

  const visibleTasks = useMemo(() => {
    const query = search.trim().toLowerCase();
    const result = data.tasks
      .filter((task) => filterQuickView(task, quickView))
      .filter((task) => selectedModule === "全部" || task.module === selectedModule)
      .filter((task) => quickView !== "当前周期" || viewMode === "全览" || isTaskInScope(task, selectedDate, viewMode))
      .filter((task) => !query || [task.title, task.module, task.owner, task.status, task.note].join(" ").toLowerCase().includes(query))
      .sort((left, right) => left.order - right.order);
    console.log("[VIEW COUNT CHECK] quickView:", quickView, "visibleTasks:", result.length, "activeTasks:", activeTasks.length);
    return result;
  }, [data.tasks, quickView, search, selectedDate, selectedModule, viewMode]);

  const sortedTasks = useMemo(() => {
    const list = [...visibleTasks];
    if (sortMode === "default") return list;
    const dir = sortDir === "asc" ? 1 : -1;
    return list.sort((a, b) => {
      let cmp = 0;
      if (sortMode === "priority") { cmp = (priorityWeight[a.priority] ?? 99) - (priorityWeight[b.priority] ?? 99); }
      else if (sortMode === "status") { cmp = (statusWeight[a.status] ?? 99) - (statusWeight[b.status] ?? 99); }
      else if (sortMode === "endDate") { cmp = (a.end || "").localeCompare(b.end || ""); }
      else if (sortMode === "startDate") { cmp = (a.start || "").localeCompare(b.start || ""); }
      else if (sortMode === "module") { cmp = (a.module || "").localeCompare(b.module || "", "zh"); }
      else if (sortMode === "owner") { cmp = (a.owner || "").localeCompare(b.owner || "", "zh"); }
      return cmp * dir;
    });
  }, [visibleTasks, sortMode, sortDir]);

  const displayTasks = sortedTasks;

  const dailyTasks = useMemo(() => {
    const selectedIds = dailyPlacements.map((placement) => placement.taskId);
    return data.tasks
      .filter((task) => selectedIds.includes(task.id))
      .filter((task) => !task.deletedAt)
      .sort((left, right) => {
        const leftDone = left.status === "已完成" ? 1 : 0;
        const rightDone = right.status === "已完成" ? 1 : 0;
        return leftDone - rightDone || selectedIds.indexOf(left.id) - selectedIds.indexOf(right.id);
      });
  }, [dailyPlacements, data.tasks]);

  const dailyCandidateTasks = useMemo(() => {
    return data.tasks
      .filter((task) => !task.deletedAt && task.status !== "已完成")
      .sort((left, right) => left.order - right.order);
  }, [data.tasks]);

  const summaryTasks = useMemo(() => {
    return data.tasks
      .filter((task) => !task.deletedAt)
      .filter((task) => taskOverlapsPeriod(task, selectedDate, viewMode))
      .sort((left, right) => left.order - right.order);
  }, [data.tasks, selectedDate, viewMode]);

  const activeCount = visibleTasks.filter((task) => task.status === "推进中").length;
  const doneCount = visibleTasks.filter((task) => task.status === "已完成").length;
  const canvasOwnerTask = canvasOwnerTaskId ? data.tasks.find((task) => task.id === canvasOwnerTaskId && !task.deletedAt) ?? null : null;
  const workspaceTitle = workspaceMode === "daily"
    ? "今日任务"
    : workspaceMode === "summary"
      ? "任务总结"
      : workspaceMode === "canvas"
        ? `任务画布${canvasOwnerTask ? ` · ${canvasOwnerTask.title}` : ""}`
        : getWorkspaceTitle(viewMode, quickView);
  const showWeekStrip = workspaceMode === "planner" && viewMode === "周" && quickView === "当前周期";
  const isTrashPage = workspaceMode === "planner" && quickView === "回收站";

  useEffect(() => {
    if (workspaceMode === "canvas" && canvasOwnerTaskId && !canvasOwnerTask) {
      openPlanner();
    }
  }, [canvasOwnerTask, canvasOwnerTaskId, openPlanner, workspaceMode]);

  async function saveTask(task: PlannerTask) {
    const normalized = { ...task, end: task.end < task.start ? task.start : task.end };
    const exists = data.tasks.some((item) => item.id === normalized.id);
    const nextTasks = exists
      ? data.tasks.map((item) => (item.id === normalized.id ? markTaskForLocalChange(normalized, "update") : item))
      : [...data.tasks, markTaskForLocalChange(normalized, "create")];
    const nextModules = unique([...usableModules, normalized.module]);
    if (!await commit({ tasks: nextTasks, modules: nextModules })) return;
    if (!exists && workspaceMode === "daily") {
      await addDailyTaskId(today, normalized.id);
    }
    showToast(exists ? "任务已更新" : "已添加任务", "success");
    setEditingTask(null);
  }

  // onUpdate: save a single task's field change (used by TaskCard inline edits)
  async function updateTask(task: PlannerTask) {
    const nextTasks = data.tasks.map((item) => (item.id === task.id ? markTaskForLocalChange(task, "update") : item));
    await commit({ ...data, tasks: nextTasks });
  }

  async function softDeleteTask(task: PlannerTask) {
    if (!await commit({ ...data, tasks: data.tasks.map((item) => (item.id === task.id ? markTaskForLocalChange({ ...item, deletedAt: new Date().toISOString() }, "delete") : item)) })) return;
    showToast("任务已移入回收站", "success");
  }

  async function restoreTask(task: PlannerTask) {
    if (!await commit({ ...data, tasks: data.tasks.map((item) => (item.id === task.id ? markTaskForLocalChange({ ...item, deletedAt: null }, "update") : item)) })) return;
    showToast("任务已恢复", "success");
  }

  async function permanentlyDeleteTask(task: PlannerTask) {
    if (!await commit({ ...data, tasks: data.tasks.filter((item) => item.id !== task.id) })) return;
    showToast("任务已彻底删除", "success");
  }

  async function moveTask(task: PlannerTask, direction: -1 | 1) {
    if (sortMode !== "default") {
      showToast("当前排序模式下不可手动调整顺序，请切换到默认排序", "error");
      return;
    }
    const index = displayTasks.findIndex((item) => item.id === task.id);
    const target = displayTasks[index + direction];
    if (!target) return;
    await commit({
      ...data,
      tasks: data.tasks.map((item) => {
        if (item.id === task.id) return markTaskForLocalChange({ ...item, order: target.order }, "update");
        if (item.id === target.id) return markTaskForLocalChange({ ...item, order: task.order }, "update");
        return item;
      }),
    });
  }

  async function dropOnTask(target: PlannerTask) {
    if (sortMode !== "default") {
      showToast("当前排序模式下不可拖拽排序，请切换到默认排序", "error");
      setDraggingTaskID(null);
      return;
    }
    if (!draggingTaskID || draggingTaskID === target.id) return;
    const dragging = displayTasks.find((task) => task.id === draggingTaskID);
    if (!dragging) return;
    await commit({
      ...data,
      tasks: data.tasks.map((item) => {
        if (item.id === dragging.id) return markTaskForLocalChange({ ...item, order: target.order - 0.5 }, "update");
        return item;
      }).sort((left, right) => left.order - right.order).map((item, index) => (
        item.order === (index + 1) * 10 ? item : markTaskForLocalChange({ ...item, order: (index + 1) * 10 }, "update")
      )),
    });
    setDraggingTaskID(null);
  }

  async function copyToClipboard(text: string, successMessage: string, errorMessage: string) {
    try {
      await navigator.clipboard.writeText(text);
      showToast(successMessage, "success");
    } catch (err) {
      showToast(`${errorMessage}: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  function startNewTask() {
    setEditingTask(emptyTask(usableModules, workspaceMode === "daily" ? today : selectedDate));
  }

  async function addDailyTaskId(date: string, taskId: string) {
    try {
      await plannerRepository.addDailyPlacement(date, taskId);
      const syncConfig = lanSyncService.readConfig();
      if (syncConfig.host.trim()) {
        try {
          const remotePlacement = await lanSyncService.addDailyPlacement(syncConfig, date, taskId);
          await plannerRepository.upsertDailyPlacements([remotePlacement]);
        } catch (syncErr) {
          showToast(`已添加到今日任务，LAN 同步失败: ${syncErr instanceof Error ? syncErr.message : String(syncErr)}`, "error");
          if (date === today) await loadDailyPlacements();
          return;
        }
      }
      if (date === today) await loadDailyPlacements();
      showToast(syncConfig.host.trim() ? "已添加到今日任务并同步 LAN" : "已添加到今日任务", "success");
    } catch (err) {
      showToast(`添加今日任务失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function removeDailyTaskId(date: string, taskId: string) {
    try {
      const existingPlacement = (await plannerRepository.loadDailyPlacements(date))
        .find((placement) => placement.taskId === taskId && !placement.deletedAt);
      await plannerRepository.removeDailyPlacement(date, taskId);
      const syncConfig = lanSyncService.readConfig();
      if (syncConfig.host.trim() && existingPlacement) {
        try {
          const remotePlacement = await lanSyncService.removeDailyPlacement(syncConfig, existingPlacement.id);
          await plannerRepository.upsertDailyPlacements([remotePlacement]);
        } catch (syncErr) {
          showToast(`已从今日任务移除，LAN 同步失败: ${syncErr instanceof Error ? syncErr.message : String(syncErr)}`, "error");
          if (date === today) await loadDailyPlacements();
          return;
        }
      }
      if (date === today) await loadDailyPlacements();
      showToast(syncConfig.host.trim() ? "已从今日任务移除并同步 LAN" : "已从今日任务移除", "success");
    } catch (err) {
      showToast(`移除今日任务失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  function openTaskCanvas(task: PlannerTask) {
    setCanvasOwnerTaskId(task.id);
    setWorkspaceMode("canvas");
  }

  async function addCanvasText() {
    if (!canvasOwnerTaskId) {
      showToast("请先从任务卡片进入画布", "error");
      return;
    }
    try {
      const offset = (canvasItems.filter((item) => !item.deletedAt).length % 8) * 18;
      const item = await plannerRepository.addTaskCanvasTextItem(canvasOwnerTaskId, "双击编辑文字", 160 + offset, 120 + offset);
      setCanvasItems((current) => [...current, item]);
      showToast("已添加文字", "success");
    } catch (err) {
      showToast(`添加文字失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function addCanvasImage() {
    if (!canvasOwnerTaskId) {
      showToast("请先从任务卡片进入画布", "error");
      return;
    }
    try {
      const { open } = await import("@tauri-apps/plugin-dialog");
      const filePath = await open({
        filters: [{ name: "图片", extensions: ["png", "jpg", "jpeg", "webp"] }],
        multiple: false,
      });
      if (!filePath) {
        showToast("已取消添加图片", "success");
        return;
      }
      const sourcePath = typeof filePath === "string" ? filePath : (filePath as { path: string }).path;
      await addCanvasImageFromPath(sourcePath);
    } catch (err) {
      showToast(`添加图片失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function addCanvasImageFromPath(sourcePath: string, x?: number, y?: number) {
    if (!canvasOwnerTaskId) {
      showToast("请先从任务卡片进入画布", "error");
      return;
    }
    try {
      const copiedPath = await plannerRepository.importCanvasImage(sourcePath);
      const offset = (canvasItems.filter((item) => !item.deletedAt).length % 8) * 18;
      const item = await plannerRepository.addTaskCanvasImageItem(
        canvasOwnerTaskId,
        copiedPath,
        x ?? 180 + offset,
        y ?? 140 + offset,
      );
      setCanvasItems((current) => [...current, item]);
      showToast("已添加图片", "success");
    } catch (err) {
      showToast(`添加图片失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  async function updateCanvasItem(item: TaskCanvasItem) {
    try {
      const updated = await plannerRepository.updateTaskCanvasItem(item);
      setCanvasItems((current) => current.map((existing) => existing.id === updated.id ? updated : existing));
    } catch (err) {
      showToast(`保存画布位置失败: ${err instanceof Error ? err.message : String(err)}`, "error");
      await loadCanvasItems();
    }
  }

  async function removeCanvasItem(id: string) {
    try {
      await plannerRepository.deleteTaskCanvasItem(id);
      setCanvasItems((current) => current.filter((item) => item.id !== id));
      showToast("已从任务画布移除", "success");
    } catch (err) {
      showToast(`移出任务画布失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  }

  function saveLanSyncConfig(config: LanSyncConfig): LanSyncConfig {
    const saved = lanSyncService.saveConfig(config);
    showToast("已保存 LAN 服务器地址", "success");
    return saved;
  }

  async function testLanSync(config: LanSyncConfig): Promise<LanSyncHealth | null> {
    try {
      const saved = lanSyncService.saveConfig(config);
      const health = await lanSyncService.checkHealth(saved);
      showToast("LAN 服务器连接成功", "success");
      return health;
    } catch (err) {
      showToast(describeLanConnectionError(err), "error");
      return null;
    }
  }

  async function pullLanSync(config: LanSyncConfig): Promise<string | null> {
    try {
      const saved = lanSyncService.saveConfig(config);
      const url = `http://${saved.host}:${saved.port}/api/v1/tasks`;
      console.log("[SYNC PULL] url:", url);
      const result = await lanSyncService.pullPlannerData(saved);
      console.log("[SYNC PULL] tasks:", result.taskCount, "modules:", result.moduleCount);
      if (result.dailyPlacements) {
        await plannerRepository.replaceDailyPlacementsFromSync(result.dailyPlacements);
      }
      const merged = mergePulledPlannerData(data, result.data);
      await plannerRepository.savePlannerData(merged.data);
      setData(merged.data);
      setSyncConflicts(merged.conflicts);
      if (result.dailyPlacements) await loadDailyPlacements();
      const dailyText = typeof result.dailyPlacementCount === "number" ? `、今日任务 ${result.dailyPlacementCount} 项` : "";
      const message = `已拉取 ${result.taskCount} 项任务、${result.moduleCount} 个模块${dailyText}`;
      setSyncActivity({ lastSyncTime: new Date().toISOString(), lastSyncResult: "拉取完成", lastSyncCount: result.taskCount });
      showToast(message, "success");
      return message;
    } catch (err) {
      const message = `LAN 拉取失败: ${err instanceof Error ? err.message : String(err)}`;
      setSyncActivity({ lastSyncTime: new Date().toISOString(), lastSyncResult: "拉取失败", lastSyncCount: 0 });
      showToast(message, "error");
      return null;
    }
  }

  async function pushLanSync(config: LanSyncConfig): Promise<string | null> {
    const pendingIds = data.tasks
      .filter(isPushableTask)
      .map((task) => task.id);
    if (pendingIds.length === 0) {
      const message = "没有待同步的任务";
      setSyncActivity({ lastSyncTime: new Date().toISOString(), lastSyncResult: message, lastSyncCount: 0 });
      showToast(message, "success");
      return message;
    }

    const syncing = markTasksSyncing(data, pendingIds);
    try {
      const saved = lanSyncService.saveConfig(config);
      if (!await commit(syncing)) return null;
      const result = await lanSyncService.pushPlannerData(saved, syncing);
      const accepted = mergeAcceptedSyncTasks(syncing, result.acceptedTasks);
      const next = markRejectedSyncTasks(accepted, result.rejectedTasks);
      await plannerRepository.savePlannerData(next);
      setData(next);
      const conflicts = await loadRejectedConflictSnapshots(saved, next, result.rejectedTasks);
      setSyncConflicts((current) => mergeSyncConflicts(current, conflicts, next));
      const message = `推送完成：成功 ${result.accepted}，冲突/失败 ${result.rejected}`;
      setSyncActivity({ lastSyncTime: new Date().toISOString(), lastSyncResult: result.rejected > 0 ? "推送完成，存在冲突或失败" : "推送完成", lastSyncCount: result.accepted });
      showToast(message, result.rejected > 0 ? "error" : "success");
      return message;
    } catch (err) {
      const failed = markTasksSyncFailed(syncing, pendingIds);
      try {
        await plannerRepository.savePlannerData(failed);
        setData(failed);
      } catch (saveError) {
        console.error("[LAN Sync] failed to persist retry state:", saveError);
      }
      setSyncActivity({ lastSyncTime: new Date().toISOString(), lastSyncResult: "推送失败", lastSyncCount: 0 });
      const message = `网络不可用，已保存本地修改: ${err instanceof Error ? err.message : String(err)}`;
      showToast(message, "error");
      return null;
    }
  }

  async function loadRejectedConflictSnapshots(config: LanSyncConfig, next: PlannerData, rejected: SyncRejectedTask[]): Promise<TaskSyncConflict[]> {
    const conflicts = rejected.filter((item) => item.reason === "version_conflict");
    if (conflicts.length === 0) return [];

    let serverById = new Map<string, PlannerTask>();
    try {
      const remote = await lanSyncService.pullPlannerData(config);
      serverById = new Map(remote.data.tasks.map((task) => [task.id, task]));
    } catch (err) {
      showToast("已发现冲突，但暂时无法读取服务器版本", "error");
    }

    const localById = new Map(next.tasks.map((task) => [task.id, task]));
    return conflicts.flatMap((item) => {
      const localTask = localById.get(item.id);
      if (!localTask) return [];
      return [{ id: item.id, localTask, serverTask: serverById.get(item.id) ?? null, serverVersion: item.serverVersion }];
    });
  }

  async function resolveSyncConflict(conflict: TaskSyncConflict, choice: "local" | "server"): Promise<void> {
    if (choice === "server" && !conflict.serverTask) {
      showToast("请先拉取服务器版本后再选择", "error");
      return;
    }

    const nextTasks = data.tasks.map((task) => {
      if (task.id !== conflict.id) return task;
      if (choice === "server" && conflict.serverTask) return { ...conflict.serverTask, syncStatus: "synced" as const };
      const serverVersion = conflict.serverTask?.version ?? conflict.serverVersion ?? task.version ?? 1;
      return {
        ...task,
        // The server accepts the current server version and advances it on success.
        version: Math.max(serverVersion + 1, 1),
        syncStatus: task.deletedAt ? "pending_delete" as const : "pending_update" as const,
      };
    });
    if (!await commit({ ...data, tasks: nextTasks })) return;
    setSyncConflicts((current) => current.filter((item) => item.id !== conflict.id));
    showToast(choice === "server" ? "已使用服务器版本" : "已保留本地版本，可重新同步", "success");
  }

  async function migrateLegacyDailySelections() {
    const legacy = readLegacyDailySelections();
    const entries = Object.entries(legacy).filter(([, ids]) => ids.length > 0);
    if (entries.length === 0) return;

    try {
      const knownTaskIds = new Set(data.tasks.map((task) => task.id));
      for (const [date, ids] of entries) {
        const existing = await plannerRepository.loadDailyPlacements(date);
        if (existing.length > 0) continue;
        for (const taskId of ids) {
          if (knownTaskIds.has(taskId)) {
            await plannerRepository.addDailyPlacement(date, taskId);
          }
        }
      }
      window.localStorage?.setItem(migratedDailyBoardStorageKey, JSON.stringify(legacy));
      window.localStorage?.removeItem(legacyDailyBoardStorageKey);
      if (workspaceMode === "daily") await loadDailyPlacements();
    } catch (err) {
      console.warn("[DailyBoard] legacy localStorage migration failed:", err);
      showToast("旧今日任务迁移失败，不影响主应用启动", "error");
    }
  }

  return (
    <main className="app-shell">
      <aside className="sidebar" aria-label="序格导航">
        <div className="sidebar-main">
          {/* 1. 品牌区 */}
          <Brand />

          {/* 2. 周期视图 */}
          <section className="side-section">
            <h2>周期视图</h2>
            <div className="segmented" role="group" aria-label="周期视图">
              {viewModes.map((mode) => (
                <button key={mode} className={viewMode === mode && workspaceMode === "planner" ? "selected" : ""} onClick={() => { openPlanner(); setViewMode(mode); }}>{mode}</button>
              ))}
            </div>
          </section>

          {/* 3. 日历周期 */}
          <section className="side-section calendar-panel">
            <h2>日历周期</h2>
            <strong>{formatPeriod(selectedDate, viewMode)}</strong>
            <div className="date-nav">
              <button aria-label="上一周期" onClick={() => setSelectedDate(shiftDate(selectedDate, viewMode, -1))}><ChevronLeft size={18} /></button>
              <button onClick={() => setSelectedDate(todayString())}>今天</button>
              <button aria-label="下一周期" onClick={() => setSelectedDate(shiftDate(selectedDate, viewMode, 1))}><ChevronRight size={18} /></button>
            </div>
          </section>

          {/* 4. 快速查看 */}
          <section className="side-section">
            <h2>快速查看</h2>
            <div className="quick-actions">
              {quickViews.map(({ value, icon: Icon, label }) => (
                <button key={value} title={label} aria-label={label} className={quickView === value && workspaceMode === "planner" ? "selected" : ""} onClick={() => { openPlanner(); setQuickView(value); }}>
                  <Icon size={16} />
                </button>
              ))}
            </div>
          </section>

          {/* 5. 工作辅助 */}
          <section className="side-section">
            <h2>工作辅助</h2>
            <div className="tool-links">
              <button className={workspaceMode === "daily" ? "selected" : ""} onClick={() => { setCanvasOwnerTaskId(null); setWorkspaceMode("daily"); }} title="今日任务">
                <ListTodo size={15} />今日任务
              </button>
              <button className={workspaceMode === "summary" ? "selected" : ""} onClick={() => { setCanvasOwnerTaskId(null); setWorkspaceMode("summary"); }} title="任务总结">
                <ClipboardList size={15} />任务总结
              </button>
            </div>
          </section>

          {/* 6. 搜索 */}
          <section className="side-section">
            <h2>搜索</h2>
            <label className="search-field">
              <Search size={15} />
              <input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="搜索工作、模块、便签" />
            </label>
          </section>

          {/* 7. 模块 */}
          <section className="side-section modules-section">
            <div className="section-row">
              <h2>模块</h2>
              <button className="icon-button" title="新增模块" aria-label="新增模块" onClick={() => setModuleModal({ kind: "add" })}><Plus size={15} /></button>
            </div>
            <ModuleButton name="全部" count={activeTasks.length} selected={selectedModule === "全部" && workspaceMode === "planner"} onClick={(name) => { openPlanner(); setSelectedModule(name); }} />
            {usableModules.map((module) => (
              <ModuleButton
                key={module}
                name={module}
                count={activeTasks.filter((task) => task.module === module).length}
                selected={selectedModule === module && workspaceMode === "planner"}
                onClick={(name) => { openPlanner(); setSelectedModule(name); }}
                onMenu={(name, x, y) => setModuleMenu({ name, x, y })}
              />
            ))}
          </section>
        </div>

        {/* 8. 个人数据 */}
        <section className="side-section personal-data">
          <h2>个人数据</h2>
          <div className="data-actions">
            <button className={quickView === "回收站" && workspaceMode === "planner" ? "selected" : ""} onClick={() => { openPlanner(); setQuickView("回收站"); }} title="回收站"><Trash2 size={14} /></button>
            <button onClick={() => setSettingsOpen(true)} title="设置"><SettingsIcon size={14} /></button>
          </div>
        </section>
      </aside>

      <section className="workspace">
        {workspaceMode === "planner" && !isTrashPage ? <header className="workspace-header">
          <h1>{workspaceTitle}</h1>
          {showWeekStrip ? (
            <nav className="week-strip" aria-label="周日期">
              {weekDays.map(({ label, value, day }) => (
                <button key={value} className={selectedDate === value ? "selected" : ""} onClick={() => setSelectedDate(value)}>
                  <span>{label}</span>
                  <strong>{day}</strong>
                </button>
              ))}
            </nav>
          ) : <div className="header-spacer" />}
          <div className="header-controls">
            <SortDropdown sortMode={sortMode} sortDir={sortDir} sortOpen={sortOpen} setSortOpen={setSortOpen} setSortMode={setSortMode} setSortDir={setSortDir} />
            <div className="density-switch" role="group" aria-label="任务卡片密度">
              <button className={density === "overview" ? "selected" : ""} onClick={() => setDensity("overview")}>速览</button>
              <button className={density === "default" ? "selected" : ""} onClick={() => setDensity("default")}>默认</button>
            </div>
            <button className="icon-btn" title="切换浅色/深色模式" onClick={toggleTheme}><Moon size={15} /></button>
            <label className="date-picker">
              <CalendarDays size={14} />
              <span>
                <small>指定日期</small>
                <input type="date" value={selectedDate} onChange={(event) => setSelectedDate(event.target.value)} />
              </span>
            </label>
          </div>
        </header> : null}
        {isTrashPage ? <WorkspaceSubpageHeader title="回收站" onBack={() => setQuickView("当前周期")} /> : null}

        <div className="workspace-content">
        {workspaceMode === "planner" ? (
          <>
            {isTrashPage ? <section className="trash-page-intro" aria-label="回收站说明">
              <p>误删的任务会保留在这里，可恢复或彻底删除。</p>
            </section> : <section className="summary-bar" aria-label="周期总结">
              <CompactMetric label="周期工作" value={displayTasks.length} />
              <CompactMetric label="推进中" value={activeCount} />
              <CompactMetric label="已完成" value={doneCount} />
              <div className="summary-copy">
                <span>总结</span>
                <p>{viewMode}排期共 {displayTasks.length} 项任务{selectedModule !== "全部" ? `，${selectedModule}` : ""}。推进中 {activeCount}，已完成 {doneCount}。</p>
              </div>
            </section>}

            <section className={`task-grid ${density}`} aria-label="任务列表">
              {displayTasks.length === 0 ? <EmptyState onAdd={startNewTask} hasTasks={data.tasks.length > 0} /> : null}
              {displayTasks.map((task) => (
                <TaskCard
                  key={task.id}
                  task={task}
                  density={density}
                  quickView={quickView}
                  onEdit={setEditingTask}
                  onUpdate={updateTask}
                  onDelete={softDeleteTask}
                  onRestore={restoreTask}
                  onPermanentDelete={permanentlyDeleteTask}
                  onMove={moveTask}
                  onDragStart={setDraggingTaskID}
                  onDrop={dropOnTask}
                  modules={usableModules}
                  onOpenCanvas={openTaskCanvas}
                />
              ))}
            </section>
          </>
        ) : workspaceMode === "daily" ? (
          <DailyBoard
            tasks={dailyTasks}
            availableTasks={dailyCandidateTasks}
            addedTaskIds={dailyPlacements.map((placement) => placement.taskId)}
            density={density}
            today={today}
            onAdd={startNewTask}
            onAddTask={(taskId) => addDailyTaskId(today, taskId)}
            onRemoveTask={(taskId) => removeDailyTaskId(today, taskId)}
            onEdit={setEditingTask}
            onUpdate={updateTask}
            onDelete={softDeleteTask}
            onDragStart={() => undefined}
            onDrop={() => undefined}
            modules={usableModules}
            onOpenCanvas={openTaskCanvas}
            onBack={openPlanner}
          />
        ) : workspaceMode === "canvas" ? (
          canvasOwnerTask ? (
            <TaskCanvas
              ownerTask={canvasOwnerTask}
              items={canvasItems}
              onAddText={addCanvasText}
              onAddImage={addCanvasImage}
              onImportImage={addCanvasImageFromPath}
              onUpdateItem={updateCanvasItem}
              onRemoveItem={removeCanvasItem}
              onBack={openPlanner}
            />
          ) : null
        ) : (
          <SummaryBoard
            tasks={summaryTasks}
            viewMode={viewMode}
            periodLabel={formatPeriod(selectedDate, viewMode)}
            periodRange={formatReportPeriod(selectedDate, viewMode)}
            today={today}
            onCopySummary={(text) => copyToClipboard(text, "已复制任务总结", "复制任务总结失败")}
            onCopyTable={(text) => copyToClipboard(text, "已复制任务表格", "复制任务表格失败")}
            onBack={openPlanner}
          />
        )}

        </div>
        {workspaceMode !== "canvas" && !isTrashPage ? <button className="floating-add" title="新增任务" aria-label="新增任务" onClick={startNewTask}>
          <CirclePlus size={22} />
        </button> : null}
      </section>

      {editingTask ? <TaskDialog task={editingTask} modules={usableModules} onCancel={() => setEditingTask(null)} onSave={saveTask} /> : null}
      {moduleModal ? <ModuleModal modal={moduleModal} modules={usableModules} onClose={() => setModuleModal(null)} onAdd={handleModuleAdd} onRename={handleModuleRename} onDelete={handleModuleDelete} /> : null}
      {moduleMenu ? (
        <ModuleContextMenu
          menu={moduleMenu}
          onClose={() => setModuleMenu(null)}
          onRename={(name) => { setModuleMenu(null); setModuleModal({ kind: "rename", name }); }}
          onDelete={(name) => { setModuleMenu(null); setModuleModal({ kind: "delete", name }); }}
        />
      ) : null}
      {settingsOpen ? (
        <SettingsPanel
          onClose={() => setSettingsOpen(false)}
          onExport={handleExport}
          onImport={handleImport}
          onCreateBackup={handleCreateBackup}
          onListBackups={loadBackups}
          onRestoreBackup={handleRestoreBackup}
          themeMode={themeMode}
          onThemeModeChange={changeThemeMode}
          initialLanSyncConfig={lanSyncService.readConfig()}
          onSaveLanSyncConfig={saveLanSyncConfig}
          onTestLanSync={testLanSync}
          onPullLanSync={pullLanSync}
          onPushLanSync={pushLanSync}
          syncOverview={syncOverview}
          syncConflicts={syncConflicts}
          onResolveSyncConflict={resolveSyncConflict}
        />
      ) : null}
      {backupList !== null ? <BackupListModal backups={backupList} onClose={() => setBackupList(null)} /> : null}
      {toast ? <div className={`toast toast-${toast.kind}`}>{toast.message}</div> : null}
    </main>
  );
}

// ══════════════════════════════════════════
// Sort dropdown
// ══════════════════════════════════════════

function SortDropdown(props: {
  sortMode: SortField; sortDir: "asc" | "desc"; sortOpen: boolean;
  setSortOpen: (v: boolean) => void; setSortMode: (v: SortField) => void;
  setSortDir: (v: "asc" | "desc") => void;
}) {
  return (
    <div className="sort-control">
      <button className="sort-trigger" onClick={() => props.setSortOpen(!props.sortOpen)} title="排序字段">
        <ArrowUpDown size={13} />
        <span>{sortFields.find((f) => f.value === props.sortMode)?.label ?? "默认"}</span>
      </button>
      <button className="sort-dir-btn" onClick={() => props.setSortDir(props.sortDir === "asc" ? "desc" : "asc")} title={props.sortDir === "asc" ? "升序" : "降序"}>
        {props.sortDir === "asc" ? <ArrowUp size={13} /> : <ArrowDown size={13} />}
      </button>
      {props.sortOpen ? (
        <>
          <div className="sort-backdrop" onClick={() => props.setSortOpen(false)} />
          <div className="sort-dropdown">
            {sortFields.map((f) => (
              <button key={f.value} className={props.sortMode === f.value ? "selected" : ""} onClick={() => { props.setSortMode(f.value); props.setSortOpen(false); }}>
                {f.label}
              </button>
            ))}
          </div>
        </>
      ) : null}
    </div>
  );
}

function WorkspaceSubpageHeader({ title, onBack }: { title: string; onBack: () => void }) {
  return (
    <header className="workspace-subpage-header">
      <button type="button" className="subpage-back" onClick={onBack}><ChevronLeft size={16} />返回</button>
      <h1>{title}</h1>
    </header>
  );
}

// ══════════════════════════════════════════
// Components
// ══════════════════════════════════════════

function Brand() {
  return (
    <div className="brand">
      <img className="brand-mark" src={brandIconUrl} alt="" aria-hidden="true" />
      <strong>序格</strong>
    </div>
  );
}

function IncompleteIcon({ size = 16 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 16 16" aria-hidden="true" focusable="false">
      <circle cx="8" cy="8" r="5.4" fill="none" stroke="currentColor" strokeWidth="1.6" strokeDasharray="2 2" />
      <path d="M5.2 8h5.6" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
    </svg>
  );
}

function ModuleButton(props: { name: string; count: number; selected: boolean; onClick: (name: string) => void; onMenu?: (name: string, x: number, y: number) => void }) {
  return (
    <div
      className={`module-row ${props.selected ? "selected" : ""}`}
      onContextMenu={(event) => {
        event.preventDefault();
        if (!props.onMenu) return;
        props.onMenu(props.name, event.clientX, event.clientY);
      }}
    >
      <button className="module-main" onClick={() => props.onClick(props.name)}>
        <span>{props.name}</span>
        <span className="module-badge">{props.count}</span>
      </button>
    </div>
  );
}

function ModuleContextMenu(props: {
  menu: { name: string; x: number; y: number };
  onClose: () => void;
  onRename: (name: string) => void;
  onDelete: (name: string) => void;
}) {
  return (
    <>
      <div className="module-menu-backdrop" onClick={props.onClose} onContextMenu={(event) => { event.preventDefault(); props.onClose(); }} />
      <div className="module-menu" style={{ left: props.menu.x, top: props.menu.y }} role="menu">
        <button onClick={() => props.onRename(props.menu.name)} role="menuitem">编辑</button>
        <button onClick={() => props.onDelete(props.menu.name)} role="menuitem">删除</button>
      </div>
    </>
  );
}

function CompactMetric(props: { label: string; value: number }) {
  return (
    <div className="metric">
      <span>{props.label}</span>
      <strong>{props.value}</strong>
    </div>
  );
}

function TaskDialog(props: { task: PlannerTask; modules: string[]; onCancel: () => void; onSave: (task: PlannerTask) => Promise<void> }) {
  const [draft, setDraft] = useState(props.task);
  const [error, setError] = useState("");
  const moduleOptions = useMemo(() => unique([...props.modules, draft.module || "其他"]), [draft.module, props.modules]);
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!draft.title.trim()) {
      setError("请先输入任务标题");
      return;
    }
    setError("");
    await props.onSave({ ...draft, title: draft.title.trim(), module: draft.module.trim() || "其他", owner: draft.owner.trim() || "我" });
  }
  return (
    <div className="dialog-backdrop" role="presentation">
      <form className="task-dialog" onSubmit={submit}>
        <header>
          <h2>{props.task.title ? "编辑任务" : "新增任务"}</h2>
          <button type="button" aria-label="关闭" onClick={props.onCancel}><X size={16} /></button>
        </header>
        <label>任务标题<input value={draft.title} onChange={(event) => { setError(""); setDraft({ ...draft, title: event.target.value }); }} autoFocus /></label>
        {error ? <p className="form-error">{error}</p> : null}
        <div className="form-grid">
          <label>开始日期<input type="date" value={draft.start} onChange={(event) => setDraft({ ...draft, start: event.target.value })} /></label>
          <label>结束日期<input type="date" value={draft.end} onChange={(event) => setDraft({ ...draft, end: event.target.value })} /></label>
          <label>模块<select value={draft.module} onChange={(event) => setDraft({ ...draft, module: event.target.value })}>{moduleOptions.map((module) => <option key={module} value={module}>{module}</option>)}</select></label>
          <label>负责人<input value={draft.owner} onChange={(event) => setDraft({ ...draft, owner: event.target.value })} /></label>
          <label>优先级<select value={draft.priority} onChange={(event) => setDraft({ ...draft, priority: event.target.value as TaskPriority })}>{priorities.map((item) => <option key={item}>{item}</option>)}</select></label>
          <label>状态<select value={draft.status} onChange={(event) => setDraft({ ...draft, status: event.target.value as TaskStatus })}>{statuses.map((item) => <option key={item}>{item}</option>)}</select></label>
        </div>
        <div className="color-row">{noteColors.map((color) => <button type="button" key={color} className={`swatch note-${color} ${draft.noteColor === color ? "selected" : ""}`} onClick={() => setDraft({ ...draft, noteColor: color })} />)}</div>
        <label>便签<textarea value={draft.note} onChange={(event) => setDraft({ ...draft, note: event.target.value })} /></label>
        <footer>
          <button type="button" onClick={props.onCancel}>取消</button>
          <button type="submit" className="primary">保存</button>
        </footer>
      </form>
    </div>
  );
}

function ModuleModal(props: {
  modal: { kind: "add" } | { kind: "rename"; name: string } | { kind: "delete"; name: string };
  modules: string[]; onClose: () => void;
  onAdd: (name: string) => void; onRename: (oldName: string, newName: string) => void; onDelete: (name: string) => void;
}) {
  const modal = props.modal;
  const [value, setValue] = useState(modal.kind === "rename" ? modal.name : "");
  if (modal.kind === "delete") {
    return (
      <div className="dialog-backdrop" role="presentation">
        <div className="modal-box">
          <header><h2>删除模块</h2><button type="button" aria-label="关闭" onClick={props.onClose}><X size={16} /></button></header>
          <p className="modal-body">确定删除模块"{modal.name}"？该模块下的任务将移动到"其他"。</p>
          <footer>
            <button onClick={props.onClose}>取消</button>
            <button className="primary danger" onClick={() => props.onDelete(modal.name)}>确认删除</button>
          </footer>
        </div>
      </div>
    );
  }
  return (
    <div className="dialog-backdrop" role="presentation">
      <form className="modal-box" onSubmit={(e) => { e.preventDefault(); if (modal.kind === "add") props.onAdd(value); else props.onRename(modal.name, value); }}>
        <header><h2>{modal.kind === "add" ? "新增模块" : "重命名模块"}</h2><button type="button" aria-label="关闭" onClick={props.onClose}><X size={16} /></button></header>
        <label>模块名称<input value={value} onChange={(e) => setValue(e.target.value)} autoFocus placeholder="输入模块名称" /></label>
        <footer>
          <button type="button" onClick={props.onClose}>取消</button>
          <button type="submit" className="primary">确定</button>
        </footer>
      </form>
    </div>
  );
}

function BackupListModal(props: { backups: BackupInfo[]; onClose: () => void }) {
  return (
    <div className="dialog-backdrop" role="presentation">
      <div className="modal-box backup-list-modal">
        <header><h2>备份列表</h2><button type="button" aria-label="关闭" onClick={props.onClose}><X size={16} /></button></header>
        {props.backups.length === 0 ? (
          <p className="modal-body">暂无备份文件。</p>
        ) : (
          <ul className="backup-list">
            {props.backups.map((b) => (
              <li key={b.file_name}>
                <strong>{b.file_name}</strong>
                <span>{formatFileSize(b.file_size)}</span>
              </li>
            ))}
          </ul>
        )}
        <footer><button onClick={props.onClose}>关闭</button></footer>
      </div>
    </div>
  );
}

function formatFileSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1048576) return `${(bytes / 1024).toFixed(0)} KB`;
  return `${(bytes / 1048576).toFixed(1)} MB`;
}

function EmptyState({ onAdd, hasTasks }: { onAdd: () => void; hasTasks: boolean }) {
  return (
    <div className="empty-state">
      <strong>{hasTasks ? "当前筛选没有匹配的任务" : "这里还没有任务"}</strong>
      <p>{hasTasks ? "试试调整搜索、模块筛选或切换周期视图。" : "点击右下角 + 添加第一个任务"}</p>
      {!hasTasks ? <button onClick={onAdd}>新增任务</button> : null}
    </div>
  );
}

// ══════════════════════════════════════════
// Utilities
// ══════════════════════════════════════════

function dateToLocalDateString(d: Date): string {
  const year = d.getFullYear();
  const month = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function todayString() { return dateToLocalDateString(new Date()); }
function unique(values: string[]) { return [...new Set(values.map((v) => v.trim()).filter(Boolean))]; }

function readStoredThemeMode(): ThemeMode {
  if (typeof window === "undefined") return "system";
  const value = window.localStorage?.getItem(themeStorageKey);
  return themeModeValues.includes(value as ThemeMode) ? (value as ThemeMode) : "system";
}

function readLegacyDailySelections(): Record<string, string[]> {
  if (typeof window === "undefined") return {};
  const raw = window.localStorage?.getItem(legacyDailyBoardStorageKey);
  if (!raw) return {};
  try {
    const parsed = JSON.parse(raw) as unknown;
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return {};
    return Object.fromEntries(Object.entries(parsed).map(([date, ids]) => [
      date,
      Array.isArray(ids) ? ids.filter((id): id is string => typeof id === "string") : [],
    ]));
  } catch {
    return {};
  }
}

function getSystemTheme(): "light" | "dark" {
  if (typeof window === "undefined") return "light";
  return window.matchMedia?.("(prefers-color-scheme: dark)").matches ? "dark" : "light";
}

function filterQuickView(task: PlannerTask, quickView: QuickView) {
  if (quickView === "回收站") return Boolean(task.deletedAt);
  if (task.deletedAt) return false;
  if (quickView === "当前周期") return true;
  if (quickView === "已完成") return task.status === "已完成";
  if (quickView === "未完成") return task.status !== "已完成";
  return true;
}

function isTaskInScope(task: PlannerTask, selectedDate: string, mode: ViewMode) {
  if (mode === "全览") return true;
  const start = new Date(`${task.start}T00:00:00`);
  const end = new Date(`${task.end}T23:59:59`);
  const selected = new Date(`${selectedDate}T12:00:00`);
  if (mode === "周") { const [ws, we] = weekRange(selected); return end >= ws && start <= we; }
  if (mode === "月") return start.getFullYear() === selected.getFullYear() && start.getMonth() === selected.getMonth();
  const q = Math.floor(selected.getMonth() / 3);
  return start.getFullYear() === selected.getFullYear() && Math.floor(start.getMonth() / 3) === q;
}

function taskOverlapsPeriod(task: PlannerTask, selectedDate: string, mode: ViewMode) {
  if (mode === "全览") return true;
  const [start, end] = periodDateRange(selectedDate, mode);
  return task.start <= end && task.end >= start;
}

function mergeAcceptedSyncTasks(data: PlannerData, acceptedTasks: PlannerTask[]): PlannerData {
  const acceptedById = new Map(acceptedTasks.map((task) => [task.id, task]));
  const nextTasks = data.tasks.map((task) => acceptedById.get(task.id) ?? task);
  const knownIds = new Set(nextTasks.map((task) => task.id));
  for (const task of acceptedTasks) {
    if (!knownIds.has(task.id)) nextTasks.push(task);
  }
  return { ...data, tasks: nextTasks };
}

type LocalTaskChange = "create" | "update" | "delete";

function markTaskForLocalChange(task: PlannerTask, change: LocalTaskChange): PlannerTask {
  const now = new Date().toISOString();
  const isNew = change === "create" || !task.createdAt;
  const syncStatus = task.syncStatus === "conflict"
    ? "conflict"
    : change === "delete"
    ? "pending_delete"
    : (isNew || task.syncStatus === "pending_create" ? "pending_create" : "pending_update");
  const currentVersion = Math.max(task.version ?? 1, 1);
  const version = isNew
    ? currentVersion
    : (task.syncStatus === "synced" || task.syncStatus === null || task.syncStatus === undefined
      ? currentVersion + 1
      : currentVersion);

  return {
    ...task,
    createdAt: task.createdAt ?? now,
    updatedAt: now,
    version,
    syncStatus,
    lastModifiedBy: "local_user",
  };
}

function isPushableTask(task: PlannerTask): boolean {
  return task.syncStatus === "pending_create"
    || task.syncStatus === "pending_update"
    || task.syncStatus === "pending_delete"
    || task.syncStatus === "syncing"
    || task.syncStatus === "failed";
}

function isPendingSync(status: PlannerTask["syncStatus"]): boolean {
  return status === "pending_create"
    || status === "pending_update"
    || status === "pending_delete"
    || status === "syncing";
}

function isLocalUnsynced(task: PlannerTask): boolean {
  return task.syncStatus !== "synced" && task.syncStatus !== null && task.syncStatus !== undefined;
}

function markTasksSyncing(data: PlannerData, taskIds: string[]): PlannerData {
  const ids = new Set(taskIds);
  return {
    ...data,
    tasks: data.tasks.map((task) => ids.has(task.id) ? { ...task, syncStatus: "syncing" } : task),
  };
}

function markTasksSyncFailed(data: PlannerData, taskIds: string[]): PlannerData {
  const ids = new Set(taskIds);
  return {
    ...data,
    tasks: data.tasks.map((task) => ids.has(task.id) && task.syncStatus === "syncing"
      ? { ...task, syncStatus: "failed" }
      : task),
  };
}

function markRejectedSyncTasks(data: PlannerData, rejected: SyncRejectedTask[]): PlannerData {
  const rejections = new Map(rejected.map((item) => [item.id, item]));
  return {
    ...data,
    tasks: data.tasks.map((task) => {
      const rejection = rejections.get(task.id);
      if (!rejection || task.syncStatus !== "syncing") return task;
      return { ...task, syncStatus: rejection.reason === "version_conflict" ? "conflict" : "failed" };
    }),
  };
}

function mergePulledPlannerData(local: PlannerData, remote: PlannerData): { data: PlannerData; conflicts: TaskSyncConflict[] } {
  const remoteById = new Map(remote.tasks.map((task) => [task.id, { ...task, syncStatus: "synced" as const }]));
  const mergedTasks: PlannerTask[] = [];
  const conflicts: TaskSyncConflict[] = [];

  for (const localTask of local.tasks) {
    const remoteTask = remoteById.get(localTask.id);
    if (!remoteTask) {
      // A full pull should include tombstones. Keeping an unknown local task is
      // safer than silently dropping data when a server is behind or reset.
      mergedTasks.push(localTask);
      continue;
    }
    remoteById.delete(localTask.id);

    if (localTask.syncStatus === "conflict") {
      mergedTasks.push(localTask);
      conflicts.push({ id: localTask.id, localTask, serverTask: remoteTask, serverVersion: remoteTask.version ?? null });
      continue;
    }

    if (isLocalUnsynced(localTask)) {
      const localVersion = syncBaseVersion(localTask);
      const remoteVersion = remoteTask.version ?? 1;
      if (localVersion !== remoteVersion) {
        mergedTasks.push({ ...localTask, syncStatus: "conflict" });
        conflicts.push({ id: localTask.id, localTask, serverTask: remoteTask, serverVersion: remoteVersion });
        continue;
      }
      // Keep local pending work until push resolves it. A pull must never
      // quietly discard an offline edit with the same base server version.
      mergedTasks.push(localTask);
      continue;
    }

    mergedTasks.push(remoteTask);
  }

  for (const task of remoteById.values()) mergedTasks.push(task);
  return { data: { ...remote, tasks: mergedTasks }, conflicts };
}

function syncBaseVersion(task: PlannerTask): number {
  const version = Math.max(task.version ?? 1, 1);
  return task.syncStatus === "pending_create" ? version : Math.max(version - 1, 1);
}

function describeLanConnectionError(error: unknown): string {
  const message = error instanceof Error ? error.message : String(error);
  const name = error instanceof Error ? error.name : "";
  if (name === "AbortError" || /timed?\s*out|timeout|abort/i.test(message)) {
    return "连接超时，请检查服务器状态";
  }
  if (/HTTP\s+404|接口不可用|响应结构|JSON/i.test(message)) {
    return "服务器接口不可用";
  }
  if (/服务器地址无效|请先输入服务器地址/i.test(message)) {
    return message;
  }
  if (/Failed to fetch|NetworkError|Load failed|network request failed|ECONNREFUSED|ENOTFOUND/i.test(message)) {
    return "无法连接服务器，请检查地址和局域网连接";
  }
  return "无法连接服务器，请检查地址和局域网连接";
}

function mergeSyncConflicts(current: TaskSyncConflict[], fresh: TaskSyncConflict[], data: PlannerData): TaskSyncConflict[] {
  const freshById = new Map(fresh.map((item) => [item.id, item]));
  const taskById = new Map(data.tasks.map((task) => [task.id, task]));
  for (const item of current) {
    const task = taskById.get(item.id);
    if (task?.syncStatus === "conflict" && !freshById.has(item.id)) {
      freshById.set(item.id, { ...item, localTask: task });
    }
  }
  return Array.from(freshById.values());
}

function periodDateRange(value: string, mode: Exclude<ViewMode, "全览">): [string, string] {
  const d = new Date(`${value}T12:00:00`);
  if (mode === "周") {
    const [start, end] = weekRange(d);
    return [dateToLocalDateString(start), dateToLocalDateString(end)];
  }
  if (mode === "月") {
    const start = new Date(d.getFullYear(), d.getMonth(), 1, 12);
    const end = new Date(d.getFullYear(), d.getMonth() + 1, 0, 12);
    return [dateToLocalDateString(start), dateToLocalDateString(end)];
  }
  const quarterStartMonth = Math.floor(d.getMonth() / 3) * 3;
  const start = new Date(d.getFullYear(), quarterStartMonth, 1, 12);
  const end = new Date(d.getFullYear(), quarterStartMonth + 3, 0, 12);
  return [dateToLocalDateString(start), dateToLocalDateString(end)];
}

function makeWeekDays(selectedDate: string) {
  const [start] = weekRange(new Date(`${selectedDate}T12:00:00`));
  return Array.from({ length: 7 }, (_, i) => {
    const d = new Date(start); d.setDate(start.getDate() + i);
    return { label: `周${"一二三四五六日"[i]}`, value: dateToLocalDateString(d), day: `${d.getMonth() + 1}/${d.getDate()}` };
  });
}

function weekRange(date: Date): [Date, Date] {
  const s = new Date(date); const day = s.getDay() || 7; s.setDate(s.getDate() - day + 1); s.setHours(0, 0, 0, 0);
  const e = new Date(s); e.setDate(s.getDate() + 6); e.setHours(23, 59, 59, 999);
  return [s, e];
}

function shiftDate(value: string, mode: ViewMode, dir: -1 | 1) {
  const d = new Date(`${value}T12:00:00`);
  if (mode === "周") d.setDate(d.getDate() + dir * 7);
  else if (mode === "月") d.setMonth(d.getMonth() + dir);
  else if (mode === "季度") d.setMonth(d.getMonth() + dir * 3);
  else d.setFullYear(d.getFullYear() + dir);
  return dateToLocalDateString(d);
}

function formatPeriod(value: string, mode: ViewMode) {
  const d = new Date(`${value}T12:00:00`);
  if (mode === "周") { const [s, e] = weekRange(d); return `${shortDate(s)} - ${shortDate(e)}`; }
  if (mode === "月") return `${d.getFullYear()}-${d.getMonth() + 1}`;
  if (mode === "季度") return `${d.getFullYear()} Q${Math.floor(d.getMonth() / 3) + 1}`;
  return "全部任务";
}

function formatReportPeriod(value: string, mode: ViewMode) {
  const d = new Date(`${value}T12:00:00`);
  if (mode === "周") {
    const [start, end] = weekRange(d);
    return `${fullDotDate(start)} - ${sameYear(start, end) ? monthDayDot(end) : fullDotDate(end)}`;
  }
  if (mode === "月") return `${d.getFullYear()}.${String(d.getMonth() + 1).padStart(2, "0")}`;
  if (mode === "季度") return `${d.getFullYear()}年第${Math.floor(d.getMonth() / 3) + 1}季度`;
  return "全部任务";
}

function getWorkspaceTitle(viewMode: ViewMode, quickView: QuickView) {
  if (quickView === "已完成") return "已完成";
  if (quickView === "回收站") return "回收站";
  if (quickView === "未完成") return "未完成";
  if (viewMode === "周") return "本周工作";
  if (viewMode === "月") return "本月工作";
  if (viewMode === "季度") return "本季度工作";
  return "全部工作";
}

function shortDate(d: Date) { return `${String(d.getFullYear()).slice(2)}-${d.getMonth() + 1}-${d.getDate()}`; }
function fullDotDate(d: Date) { return `${d.getFullYear()}.${monthDayDot(d)}`; }
function monthDayDot(d: Date) { return `${String(d.getMonth() + 1).padStart(2, "0")}.${String(d.getDate()).padStart(2, "0")}`; }
function sameYear(left: Date, right: Date) { return left.getFullYear() === right.getFullYear(); }
