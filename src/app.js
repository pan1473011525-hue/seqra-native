const storageKey = "work-planner-local:v2";
const legacyStorageKey = "work-planner-local:v1";
const modulesKey = "work-planner-local:modules";
const orderVersionKey = "work-planner-local:order-version";
const currentOrderVersion = "date-default-v1";
const trashRetentionDays = 15;
const today = new Date();
today.setHours(0, 0, 0, 0);

const defaultModules = ["内容生产", "客户交付", "效率工具", "运营管理", "个人事务"];

const noteColors = {
  paper: "纸白",
  sage: "鼠尾草绿",
  sky: "浅空蓝",
  lavender: "淡雾紫",
  peach: "柔桃",
  wheat: "浅麦"
};

const seedItems = [
  {
    id: "seed-1",
    title: "短视频素材排期",
    module: "内容生产",
    owner: "我",
    start: "2026-06-15",
    end: "2026-06-18",
    order: 10,
    priority: "高",
    status: "推进中",
    noteColor: "sage",
    note: "优先确认脚本和封面风格，周三前冻结选题。"
  },
  {
    id: "seed-2",
    title: "客户复盘报告",
    module: "客户交付",
    owner: "我",
    start: "2026-06-19",
    end: "2026-06-24",
    order: 20,
    priority: "中",
    status: "待开始",
    noteColor: "sky",
    note: "整理过程数据，拆成问题、动作、结果三段。"
  },
  {
    id: "seed-3",
    title: "自动化表格模板",
    module: "效率工具",
    owner: "我",
    start: "2026-07-01",
    end: "2026-07-12",
    order: 30,
    priority: "高",
    status: "规划中",
    noteColor: "lavender",
    note: "先做最小可用版，减少手工重复录入。"
  }
];

let items = cleanExpiredTrash(loadItems());
let modules = loadModules();
let viewMode = "week";
let activeView = "current";
let anchorDate = new Date(today);
let activeModule = "全部";
let focusDate = "";
let spotlightTaskId = "";
let draggedTaskId = "";
let draggedCard = null;
let moduleDialogMode = "add";
let moduleDialogTarget = "";

const els = {
  form: document.querySelector("#quickAdd"),
  title: document.querySelector("#title"),
  module: document.querySelector("#module"),
  owner: document.querySelector("#owner"),
  start: document.querySelector("#start"),
  end: document.querySelector("#end"),
  priority: document.querySelector("#priority"),
  status: document.querySelector("#status"),
  noteColor: document.querySelector("#noteColor"),
  note: document.querySelector("#note"),
  query: document.querySelector("#query"),
  moduleTabs: document.querySelector("#moduleTabs"),
  board: document.querySelector("#board"),
  rangeTitle: document.querySelector("#rangeTitle"),
  workspaceTitle: document.querySelector("#workspaceTitle"),
  viewChip: document.querySelector("#viewChip"),
  weekStrip: document.querySelector("#weekStrip"),
  focusDateInput: document.querySelector("#focusDate"),
  clearFocusDate: document.querySelector("#clearFocusDate"),
  metricTotal: document.querySelector("#metricTotal"),
  metricActive: document.querySelector("#metricActive"),
  metricDone: document.querySelector("#metricDone"),
  summaryText: document.querySelector("#summaryText"),
  cardTemplate: document.querySelector("#cardTemplate"),
  openAdd: document.querySelector("#openAdd"),
  closeAdd: document.querySelector("#closeAdd"),
  drawer: document.querySelector("#taskDrawer"),
  backdrop: document.querySelector("#drawerBackdrop"),
  addModule: document.querySelector("#addModule"),
  showCurrent: document.querySelector("#showCurrent"),
  showPast: document.querySelector("#showPast"),
  showDone: document.querySelector("#showDone"),
  showTrash: document.querySelector("#showTrash"),
  exportData: document.querySelector("#exportData"),
  importData: document.querySelector("#importData"),
  importFile: document.querySelector("#importFile"),
  moduleDialog: document.querySelector("#moduleDialog"),
  moduleDialogBackdrop: document.querySelector("#moduleDialogBackdrop"),
  moduleDialogForm: document.querySelector("#moduleDialogForm"),
  moduleDialogKicker: document.querySelector("#moduleDialogKicker"),
  moduleDialogTitle: document.querySelector("#moduleDialogTitle"),
  moduleDialogInput: document.querySelector("#moduleDialogInput"),
  cancelModuleDialog: document.querySelector("#cancelModuleDialog")
};

els.start.value = formatDate(today);
els.end.value = formatDate(addDays(today, 2));
initializeItemOrdering();
saveItems(items);

document.querySelectorAll("[data-view]").forEach((button) => {
  button.addEventListener("click", () => {
    viewMode = button.dataset.view;
    activeView = "current";
    document.querySelectorAll("[data-view]").forEach((item) => item.classList.remove("active"));
    button.classList.add("active");
    render();
  });
});

document.querySelector("#prevRange").addEventListener("click", () => moveRange(-1));
document.querySelector("#nextRange").addEventListener("click", () => moveRange(1));
document.querySelector("#todayButton").addEventListener("click", () => {
  activeView = "current";
  focusDate = "";
  anchorDate = new Date(today);
  render();
});

els.query.addEventListener("input", render);
els.start.addEventListener("change", syncEndDateWithStart);
els.end.addEventListener("change", syncEndDateWithStart);
els.openAdd.addEventListener("click", openDrawer);
els.closeAdd.addEventListener("click", closeDrawer);
els.backdrop.addEventListener("click", closeDrawer);
els.addModule.addEventListener("click", addModulePreset);
els.cancelModuleDialog.addEventListener("click", closeModuleDialog);
els.moduleDialogBackdrop.addEventListener("click", closeModuleDialog);
els.moduleDialogForm.addEventListener("submit", submitModuleDialog);
els.focusDateInput.addEventListener("change", () => {
  focusDate = els.focusDateInput.value;
  if (focusDate) {
    anchorDate = parseDate(focusDate);
    activeView = "current";
  }
  render();
});
els.clearFocusDate.addEventListener("click", () => {
  focusDate = "";
  render();
});

els.showCurrent.addEventListener("click", () => setActiveView("current"));
els.showPast.addEventListener("click", () => setActiveView("past"));
els.showDone.addEventListener("click", () => setActiveView("done"));
els.showTrash.addEventListener("click", () => setActiveView("trash"));
els.exportData.addEventListener("click", exportPlannerData);
els.importData.addEventListener("click", () => els.importFile.click());
els.importFile.addEventListener("change", importPlannerData);
els.board.addEventListener("dragover", handleBoardDragOver);
els.board.addEventListener("drop", (event) => event.preventDefault());

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") {
    closeDrawer();
    closeModuleDialog();
  }
});

window.plannerBridge?.onOpenTask((taskId) => {
  focusTask(taskId);
});

function syncEndDateWithStart() {
  els.end.min = els.start.value;
  if (els.start.value && (!els.end.value || els.end.value < els.start.value)) {
    els.end.value = els.start.value;
  }
}

els.module.addEventListener("change", () => {
  if (!els.module.value && modules.length > 0) {
    els.module.value = modules[0];
  }
});

els.form.addEventListener("submit", (event) => {
  event.preventDefault();
  if (!els.title.value.trim()) return;

  const moduleName = els.module.value.trim() || "未分组";
  ensureModule(moduleName);

  const nextItem = {
    id: crypto.randomUUID(),
    title: els.title.value.trim(),
    module: moduleName,
    owner: els.owner.value.trim() || "我",
    start: els.start.value,
    end: els.end.value < els.start.value ? els.start.value : els.end.value,
    order: getOrderForNewItem(els.start.value, els.end.value < els.start.value ? els.start.value : els.end.value),
    priority: els.priority.value,
    status: els.status.value,
    noteColor: els.noteColor.value,
    note: els.note.value.trim(),
    deletedAt: null
  };

  saveItems([nextItem, ...items]);
  els.title.value = "";
  els.note.value = "";
  closeDrawer();
  render();
});

function loadItems() {
  try {
    const raw = localStorage.getItem(storageKey) || localStorage.getItem(legacyStorageKey);
    const parsed = raw ? JSON.parse(raw) : seedItems;
    return parsed.map(normalizeItem);
  } catch {
    return seedItems.map(normalizeItem);
  }
}

function normalizeItem(item, index = 0) {
  return {
    ...item,
    id: item.id || crypto.randomUUID(),
    module: item.module || "未分组",
    owner: item.owner || "我",
    start: item.start || formatDate(today),
    end: item.end || item.start || formatDate(today),
    order: Number.isFinite(item.order) ? item.order : (index + 1) * 10,
    priority: item.priority || "中",
    status: item.status || "待开始",
    noteColor: noteColors[item.noteColor] ? item.noteColor : "paper",
    note: item.note || "",
    deletedAt: item.deletedAt || null
  };
}

function loadModules() {
  try {
    const raw = localStorage.getItem(modulesKey);
    if (!raw) return [...defaultModules];
    const stored = JSON.parse(raw);
    return uniqueList(Array.isArray(stored) ? stored : defaultModules);
  } catch {
    return [...defaultModules];
  }
}

function saveItems(nextItems) {
  items = cleanExpiredTrash(nextItems.map(normalizeItem));
  localStorage.setItem(storageKey, JSON.stringify(items));
  syncWidgetData();
}

function saveModules() {
  modules = uniqueList(modules);
  localStorage.setItem(modulesKey, JSON.stringify(modules));
  renderModuleOptions();
}

function cleanExpiredTrash(nextItems) {
  const cutoff = addDays(today, -trashRetentionDays);
  return nextItems.filter((item) => !item.deletedAt || parseDate(item.deletedAt) >= cutoff);
}

function uniqueList(values) {
  return [...new Set(values.map((value) => String(value).trim()).filter(Boolean))];
}

function ensureModule(moduleName) {
  if (!modules.includes(moduleName)) {
    modules = uniqueList([...modules, moduleName]);
    saveModules();
  }
}

function getTaskModuleOptions(currentModule = "") {
  return uniqueList([...modules, ...items.map((item) => item.module), currentModule || ""]);
}

function formatDate(date) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function formatShortDate(date) {
  return `${String(date.getFullYear()).slice(-2)}-${date.getMonth() + 1}-${date.getDate()}`;
}

function parseDate(value) {
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(year, month - 1, day);
  date.setHours(0, 0, 0, 0);
  return date;
}

function addDays(date, days) {
  const next = new Date(date);
  next.setDate(next.getDate() + days);
  return next;
}

function addMonths(date, months) {
  const next = new Date(date);
  next.setMonth(next.getMonth() + months);
  return next;
}

function startOfWeek(date) {
  const next = new Date(date);
  const day = next.getDay() || 7;
  next.setDate(next.getDate() - day + 1);
  next.setHours(0, 0, 0, 0);
  return next;
}

function startOfMonth(date) {
  return new Date(date.getFullYear(), date.getMonth(), 1);
}

function startOfQuarter(date) {
  return new Date(date.getFullYear(), Math.floor(date.getMonth() / 3) * 3, 1);
}

function endOfMonth(date) {
  return new Date(date.getFullYear(), date.getMonth() + 1, 0);
}

function endOfQuarter(date) {
  return new Date(date.getFullYear(), Math.floor(date.getMonth() / 3) * 3 + 3, 0);
}

function getRange() {
  if (viewMode === "week") {
    const start = startOfWeek(anchorDate);
    return { start, end: addDays(start, 6) };
  }
  if (viewMode === "month") {
    return { start: startOfMonth(anchorDate), end: endOfMonth(anchorDate) };
  }
  return { start: startOfQuarter(anchorDate), end: endOfQuarter(anchorDate) };
}

function getRangeTitle(range) {
  if (viewMode === "week") return `${formatShortDate(range.start)} - ${formatShortDate(range.end)}`;
  if (viewMode === "month") return `${String(range.start.getFullYear()).slice(-2)} 年 ${range.start.getMonth() + 1} 月`;
  return `${String(range.start.getFullYear()).slice(-2)} 年 Q${Math.floor(range.start.getMonth() / 3) + 1}`;
}

function getViewName() {
  if (activeView === "trash") return "回收站";
  if (activeView === "past") return "过往任务";
  if (activeView === "done") return "已完成";
  if (focusDate) return "指定日期";
  if (viewMode === "week") return "周排期";
  if (viewMode === "month") return "月排期";
  return "季度排期";
}

function getWorkspaceTitle(range) {
  if (activeView === "trash") return "回收站";
  if (activeView === "past") return "过往日期任务";
  if (activeView === "done") return "已完成任务";
  if (focusDate) return `${formatShortDate(parseDate(focusDate))} 任务`;
  if (viewMode === "week") return "本周工作";
  if (viewMode === "month") return `${range.start.getMonth() + 1} 月工作`;
  return `Q${Math.floor(range.start.getMonth() / 3) + 1} 工作`;
}

function inRange(item, range) {
  const start = parseDate(item.start);
  const end = parseDate(item.end);
  return start <= range.end && end >= range.start;
}

function moveRange(direction) {
  activeView = "current";
  focusDate = "";
  if (viewMode === "week") anchorDate = addDays(anchorDate, direction * 7);
  if (viewMode === "month") anchorDate = addMonths(anchorDate, direction);
  if (viewMode === "quarter") anchorDate = addMonths(anchorDate, direction * 3);
  render();
}

function setActiveView(nextView) {
  activeView = nextView;
  focusDate = "";
  render();
}

function getVisibleItems(range) {
  const normalized = els.query.value.trim().toLowerCase();
  const targetDate = focusDate ? parseDate(focusDate) : null;

  return items
    .filter((item) => {
      if (activeView === "trash") return Boolean(item.deletedAt);
      if (item.deletedAt) return false;
      if (activeView === "past") return parseDate(item.end) < today;
      if (activeView === "done") return item.status === "已完成";
      if (targetDate) return inRange(item, { start: targetDate, end: targetDate });
      return inRange(item, range);
    })
    .filter((item) => activeModule === "全部" || item.module === activeModule)
    .filter((item) => {
      if (!normalized) return true;
      return [item.title, item.module, item.owner, item.note, item.status]
        .join(" ")
        .toLowerCase()
        .includes(normalized);
    })
    .sort(compareItems);
}

function compareItems(a, b) {
  return (a.order - b.order) || a.start.localeCompare(b.start) || a.end.localeCompare(b.end) || a.title.localeCompare(b.title);
}

function compareItemsByTime(a, b) {
  return a.start.localeCompare(b.start) || a.end.localeCompare(b.end) || compareItems(a, b);
}

function initializeItemOrdering() {
  if (localStorage.getItem(orderVersionKey) === currentOrderVersion) return;
  items = applyDateOrder(items);
  localStorage.setItem(orderVersionKey, currentOrderVersion);
}

function applyDateOrder(nextItems) {
  const orderMap = new Map(
    [...nextItems]
      .sort(compareItemsByTime)
      .map((item, index) => [item.id, (index + 1) * 10])
  );
  return nextItems.map((item) => ({ ...item, order: orderMap.get(item.id) || item.order }));
}

function getOrderForNewItem(start, end) {
  const draft = {
    id: "__draft__",
    title: "",
    start,
    end,
    order: Number.MAX_SAFE_INTEGER
  };
  const ordered = [...items.filter((item) => !item.deletedAt), draft].sort(compareItemsByTime);
  const index = ordered.findIndex((item) => item.id === draft.id);
  const prev = ordered[index - 1]?.order;
  const next = ordered[index + 1]?.order;
  if (Number.isFinite(prev) && Number.isFinite(next) && next - prev > 1) {
    return prev + (next - prev) / 2;
  }
  if (Number.isFinite(prev)) return prev + 10;
  if (Number.isFinite(next)) return next - 10;
  return 10;
}

function renderModuleOptions() {
  els.module.replaceChildren();
  getTaskModuleOptions().forEach((module) => {
    const option = document.createElement("option");
    option.value = module;
    option.textContent = module;
    els.module.append(option);
  });
  if (!els.module.value && modules.length > 0) els.module.value = modules[0];
}

function renderModules() {
  modules = uniqueList(modules);
  const moduleList = ["全部", ...modules];
  if (!moduleList.includes(activeModule)) activeModule = "全部";

  els.moduleTabs.replaceChildren();
  moduleList.forEach((module) => {
    const count = module === "全部"
      ? items.filter((item) => !item.deletedAt).length
      : items.filter((item) => !item.deletedAt && item.module === module).length;
    const item = document.createElement("div");
    item.className = "module-tab";
    if (module === activeModule) item.classList.add("active");

    const button = document.createElement("button");
    button.className = "module-select-button";
    button.type = "button";
    button.innerHTML = `<span>${module}</span><em>${count}</em>`;
    button.addEventListener("click", () => {
      activeModule = module;
      render();
    });

    item.append(button);

    if (module !== "全部") {
      const tools = document.createElement("span");
      tools.className = "module-tools";

      const renameButton = document.createElement("button");
      renameButton.type = "button";
      renameButton.textContent = "改";
      renameButton.setAttribute("aria-label", `重命名${module}`);
      renameButton.addEventListener("click", () => renameModule(module));

      const removeButton = document.createElement("button");
      removeButton.type = "button";
      removeButton.textContent = "删";
      removeButton.setAttribute("aria-label", `删除${module}`);
      removeButton.addEventListener("click", () => deleteModule(module));

      tools.append(renameButton, removeButton);
      item.append(tools);
    }

    els.moduleTabs.append(item);
  });

  renderModuleOptions();
}

function addModulePreset() {
  openModuleDialog("add");
}

function renameModule(moduleName) {
  openModuleDialog("rename", moduleName);
}

function openModuleDialog(mode, moduleName = "") {
  moduleDialogMode = mode;
  moduleDialogTarget = moduleName;
  els.moduleDialogKicker.textContent = mode === "rename" ? "重命名" : "模块";
  els.moduleDialogTitle.textContent = mode === "rename" ? "重命名模块" : "新增模块";
  els.moduleDialogInput.value = moduleName;
  els.moduleDialog.classList.add("open");
  els.moduleDialogBackdrop.classList.add("open");
  window.setTimeout(() => {
    els.moduleDialogInput.focus();
    els.moduleDialogInput.select();
  }, 80);
}

function closeModuleDialog() {
  els.moduleDialog.classList.remove("open");
  els.moduleDialogBackdrop.classList.remove("open");
  moduleDialogTarget = "";
}

function submitModuleDialog(event) {
  event.preventDefault();
  const normalized = els.moduleDialogInput.value.trim();
  if (!normalized) return;

  if (moduleDialogMode === "rename") {
    renameModuleTo(moduleDialogTarget, normalized);
  } else {
    if (modules.includes(normalized)) {
      window.alert("这个模块名称已经存在。");
      return;
    }
    ensureModule(normalized);
    activeModule = normalized;
    closeModuleDialog();
    render();
  }
}

function renameModuleTo(moduleName, normalized) {
  if (!normalized) return;
  if (normalized === moduleName) {
    closeModuleDialog();
    return;
  }
  if (modules.includes(normalized)) {
    window.alert("这个模块名称已经存在。");
    return;
  }
  modules = modules.map((module) => (module === moduleName ? normalized : module));
  saveItems(items.map((item) => (item.module === moduleName ? { ...item, module: normalized } : item)));
  if (activeModule === moduleName) activeModule = normalized;
  saveModules();
  closeModuleDialog();
  render();
}

function deleteModule(moduleName) {
  const hasTasks = items.some((item) => item.module === moduleName && !item.deletedAt);
  const message = hasTasks
    ? `删除模块“${moduleName}”只会从左侧预设里移除，不会删除已有任务卡片。继续吗？`
    : `删除模块“${moduleName}”？`;
  if (!window.confirm(message)) return;
  modules = modules.filter((module) => module !== moduleName);
  if (activeModule === moduleName) activeModule = "全部";
  saveModules();
  render();
}

function renderBoard(visibleItems) {
  els.board.replaceChildren();
  if (visibleItems.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.innerHTML = getEmptyMessage();
    els.board.append(empty);
    return;
  }

  visibleItems.forEach((item) => {
    const card = els.cardTemplate.content.firstElementChild.cloneNode(true);
    card.dataset.taskId = item.id;
    card.classList.add(`note-${item.noteColor}`);
    if (item.id === spotlightTaskId) {
      card.classList.add("spotlight");
      window.setTimeout(() => {
        card.scrollIntoView({ behavior: "smooth", block: "center" });
      }, 80);
    }
    card.querySelector("h2").textContent = item.title;
    const prioritySelect = card.querySelector(".priority-select");
    card.querySelector(".date-label").textContent = `${item.start} / ${item.end}`;

    const statusSelect = card.querySelector(".status-select");
    const moduleSelect = card.querySelector(".module-select");
    const ownerInput = card.querySelector(".owner-input");
    const noteColorSelect = card.querySelector(".note-color-select");
    const deleteButton = card.querySelector(".delete-button");
    const dragHandle = card.querySelector(".drag-handle");
    const note = card.querySelector(".note-editor textarea");

    prioritySelect.value = item.priority;
    prioritySelect.classList.add(`priority-${item.priority}`);
    prioritySelect.disabled = Boolean(item.deletedAt);
    prioritySelect.addEventListener("change", () => updateItem(item.id, { priority: prioritySelect.value }));

    dragHandle.hidden = Boolean(item.deletedAt);
    dragHandle.draggable = !item.deletedAt;
    if (!item.deletedAt) {
      dragHandle.addEventListener("dragstart", (event) => {
        draggedTaskId = item.id;
        draggedCard = card;
        card.classList.add("dragging");
        event.dataTransfer.effectAllowed = "move";
        event.dataTransfer.setData("text/plain", item.id);
      });
      dragHandle.addEventListener("dragend", () => {
        persistBoardOrder();
        draggedTaskId = "";
        draggedCard = null;
        clearDropMarks();
        document.querySelectorAll(".work-card.dragging").forEach((node) => node.classList.remove("dragging"));
      });
    }

    statusSelect.value = item.status;
    statusSelect.disabled = Boolean(item.deletedAt);
    statusSelect.addEventListener("change", () => updateItem(item.id, { status: statusSelect.value }));

    moduleSelect.replaceChildren();
    getTaskModuleOptions(item.module).forEach((module) => {
      const option = document.createElement("option");
      option.value = module;
      option.textContent = module;
      moduleSelect.append(option);
    });
    moduleSelect.value = item.module;
    moduleSelect.disabled = Boolean(item.deletedAt);
    moduleSelect.addEventListener("change", () => {
      ensureModule(moduleSelect.value);
      updateItem(item.id, { module: moduleSelect.value });
    });

    ownerInput.value = item.deletedAt ? `删除于 ${formatShortDate(parseDate(item.deletedAt))}` : item.owner;
    ownerInput.disabled = Boolean(item.deletedAt);
    ownerInput.addEventListener("change", () => updateItem(item.id, { owner: ownerInput.value.trim() || "我" }));

    noteColorSelect.value = item.noteColor;
    noteColorSelect.disabled = Boolean(item.deletedAt);
    noteColorSelect.addEventListener("change", () => {
      updateItem(item.id, { noteColor: noteColorSelect.value });
    });

    note.value = item.note || "";
    note.disabled = Boolean(item.deletedAt);
    note.addEventListener("input", () => updateItem(item.id, { note: note.value }));

    if (item.deletedAt) {
      deleteButton.textContent = "恢复";
      deleteButton.classList.add("restore-button");
      deleteButton.setAttribute("aria-label", "恢复任务");
      deleteButton.addEventListener("click", () => restoreItem(item.id));
    } else {
      deleteButton.textContent = "⌫";
      deleteButton.addEventListener("click", () => moveItemToTrash(item.id));
    }

    els.board.append(card);
  });
}

function getDropPlacement(event, card) {
  const rect = card.getBoundingClientRect();
  return event.clientY > rect.top + rect.height / 2 ? "after" : "before";
}

function clearDropMarks() {
  document.querySelectorAll(".drop-before, .drop-after").forEach((card) => {
    card.classList.remove("drop-before", "drop-after");
  });
}

function handleBoardDragOver(event) {
  if (!draggedTaskId || !draggedCard) return;
  event.preventDefault();
  event.dataTransfer.dropEffect = "move";

  const target = event.target.closest(".work-card");
  if (!target || target === draggedCard || !els.board.contains(target)) {
    if (!target) els.board.append(draggedCard);
    return;
  }

  const placement = getDropPlacement(event, target);
  if (placement === "after") {
    target.after(draggedCard);
  } else {
    target.before(draggedCard);
  }
}

function persistBoardOrder() {
  if (!draggedTaskId) return;
  const visibleIds = [...els.board.querySelectorAll(".work-card[data-task-id]")]
    .map((card) => card.dataset.taskId)
    .filter(Boolean);
  if (visibleIds.length === 0 || !visibleIds.includes(draggedTaskId)) return;
  const orderMap = new Map(visibleIds.map((id, index) => [id, (index + 1) * 10]));
  saveItems(items.map((item) => (
    orderMap.has(item.id) ? { ...item, order: orderMap.get(item.id) } : item
  )));
  render();
}

function focusTask(taskId) {
  const item = items.find((candidate) => candidate.id === taskId);
  if (!item) return;
  activeView = item.deletedAt ? "trash" : "current";
  activeModule = "全部";
  focusDate = item.deletedAt ? "" : item.start;
  anchorDate = parseDate(item.start);
  spotlightTaskId = taskId;
  render();
  window.setTimeout(() => {
    spotlightTaskId = "";
    document.querySelector(`[data-task-id="${CSS.escape(taskId)}"]`)?.classList.remove("spotlight");
  }, 2600);
}

function getEmptyMessage() {
  if (activeView === "trash") return "<strong>回收站是空的</strong><span>删除的任务会保留 15 天，可在这里快速恢复。</span>";
  if (activeView === "past") return "<strong>暂无过往任务</strong><span>到期时间早于今天的任务会显示在这里。</span>";
  if (activeView === "done") return "<strong>暂无已完成任务</strong><span>把任务状态切换为已完成后会出现在这里。</span>";
  if (focusDate) return "<strong>这一天没有任务</strong><span>换个日期，或点击右下角添加任务。</span>";
  return "<strong>这个周期还没有排期</strong><span>点击右下角添加任务，它会自动进入当前周期视图。</span>";
}

function moveItemToTrash(id) {
  saveItems(items.map((item) => (item.id === id ? { ...item, deletedAt: formatDate(today) } : item)));
  render();
}

function restoreItem(id) {
  saveItems(items.map((item) => (item.id === id ? { ...item, deletedAt: null } : item)));
  render();
}

function updateItem(id, patch) {
  saveItems(items.map((item) => (item.id === id ? { ...item, ...patch } : item)));
  render();
}

function openDrawer() {
  els.drawer.classList.add("open");
  els.backdrop.classList.add("open");
  els.openAdd.classList.add("hidden");
  window.setTimeout(() => els.title.focus(), 180);
  syncEndDateWithStart();
}

function closeDrawer() {
  els.drawer.classList.remove("open");
  els.backdrop.classList.remove("open");
  els.openAdd.classList.remove("hidden");
}

function renderWeekStrip(range) {
  els.weekStrip.replaceChildren();
  if (viewMode !== "week" || activeView !== "current") {
    els.weekStrip.classList.add("muted");
    const span = document.createElement("span");
    span.textContent = activeView === "trash"
      ? "删除任务保留 15 天"
      : activeView === "past"
        ? "查看已过截止日期"
        : activeView === "done"
          ? "查看完成记录"
          : viewMode === "month"
            ? "按国历自然月统计"
            : "按国历自然季度统计";
    els.weekStrip.append(span);
    return;
  }

  els.weekStrip.classList.remove("muted");
  const labels = ["一", "二", "三", "四", "五", "六", "日"];
  labels.forEach((label, index) => {
    const day = addDays(range.start, index);
    const dayValue = formatDate(day);
    const item = document.createElement("button");
    item.type = "button";
    item.className = [
      dayValue === formatDate(today) ? "today" : "",
      dayValue === focusDate ? "selected" : ""
    ].filter(Boolean).join(" ");
    item.innerHTML = `<strong>周${label}</strong><em>${day.getMonth() + 1}/${day.getDate()}</em>`;
    item.addEventListener("click", () => {
      focusDate = dayValue;
      activeView = "current";
      render();
    });
    els.weekStrip.append(item);
  });
}

function renderSummary(visibleItems) {
  const done = visibleItems.filter((item) => item.status === "已完成").length;
  const active = visibleItems.filter((item) => item.status === "推进中").length;
  const modulesInView = [...new Set(visibleItems.map((item) => item.module))];
  const high = visibleItems.filter((item) => item.priority === "高");

  els.metricTotal.textContent = visibleItems.length;
  els.metricActive.textContent = active;
  els.metricDone.textContent = done;

  if (activeView === "trash") {
    els.summaryText.textContent = visibleItems.length === 0
      ? "回收站暂无任务。误删的任务会在这里保留 15 天。"
      : `回收站中有 ${visibleItems.length} 项任务，可点击任务右上角恢复；超过 15 天的删除任务会自动清理。`;
    return;
  }

  const scope = focusDate ? `${formatShortDate(parseDate(focusDate))}` : getViewName();
  els.summaryText.textContent =
    visibleItems.length === 0
      ? "当前范围暂无任务。可以切换模块、日期或添加新的工作。"
      : `${scope} 共 ${visibleItems.length} 项任务，覆盖 ${modulesInView.join("、")}。推进中 ${active} 项，已完成 ${done} 项。重点关注 ${high.map((item) => item.title).join("、") || "常规事项"}。`;
}

function renderViewButtons() {
  const map = {
    current: els.showCurrent,
    past: els.showPast,
    done: els.showDone,
    trash: els.showTrash
  };
  Object.entries(map).forEach(([key, button]) => {
    button.classList.toggle("active", key === activeView);
  });
}

function exportPlannerData() {
  const payload = {
    exportedAt: new Date().toISOString(),
    items,
    modules
  };
  const blob = new Blob([JSON.stringify(payload, null, 2)], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = `小马排期-${formatDate(today)}.json`;
  link.click();
  URL.revokeObjectURL(url);
}

function getWidgetWeekNotes() {
  const weekStart = startOfWeek(today);
  const weekEnd = addDays(weekStart, 6);
  return items
    .filter((item) => !item.deletedAt)
    .filter((item) => inRange(item, { start: weekStart, end: weekEnd }))
    .sort(compareItems)
    .slice(0, 8)
    .map((item) => ({
      id: item.id,
      title: item.title,
      module: item.module,
      status: item.status,
      note: item.note,
      noteColor: item.noteColor,
      start: item.start,
      end: item.end,
      dateLabel: item.start === item.end ? item.start : `${item.start} / ${item.end}`,
      openUrl: `workplanner://task/${item.id}`
    }));
}

function syncWidgetData() {
  if (!window.plannerBridge?.writeWidgetData) return;
  const weekStart = startOfWeek(today);
  const payload = {
    schemaVersion: 1,
    updatedAt: new Date().toISOString(),
    displaySize: "medium",
    title: "本周便签",
    subtitle: `${formatShortDate(weekStart)} - ${formatShortDate(addDays(weekStart, 6))}`,
    notes: getWidgetWeekNotes()
  };
  window.plannerBridge.writeWidgetData(payload).catch(() => {});
}

function importPlannerData(event) {
  const file = event.target.files[0];
  if (!file) return;

  const reader = new FileReader();
  reader.onload = () => {
    try {
      const payload = JSON.parse(reader.result);
      const nextItems = Array.isArray(payload.items) ? payload.items : [];
      const nextModules = Array.isArray(payload.modules) ? payload.modules : [];
      saveItems(nextItems.map(normalizeItem));
      modules = uniqueList([...defaultModules, ...nextModules, ...items.map((item) => item.module)]);
      saveModules();
      activeView = "current";
      activeModule = "全部";
      focusDate = "";
      render();
    } catch {
      window.alert("导入失败：请选择有效的小马排期 JSON 文件。");
    } finally {
      els.importFile.value = "";
    }
  };
  reader.readAsText(file);
}

function render() {
  const range = getRange();
  const visibleItems = getVisibleItems(range);
  els.rangeTitle.textContent = getRangeTitle(range);
  els.workspaceTitle.textContent = getWorkspaceTitle(range);
  els.viewChip.textContent = getViewName();
  els.focusDateInput.value = focusDate;
  els.clearFocusDate.classList.toggle("visible", Boolean(focusDate));
  renderViewButtons();
  renderWeekStrip(range);
  renderModules();
  renderSummary(visibleItems);
  renderBoard(visibleItems);
  saveModules();
  syncWidgetData();
}

render();
