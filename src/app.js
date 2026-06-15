const storageKey = "work-planner-local:v1";
const today = new Date();

const seedItems = [
  {
    id: "seed-1",
    title: "短视频素材排期",
    module: "内容生产",
    owner: "我",
    start: "2026-06-15",
    end: "2026-06-18",
    priority: "高",
    status: "推进中",
    note: "优先确认脚本和封面风格，周三前冻结选题。"
  },
  {
    id: "seed-2",
    title: "客户复盘报告",
    module: "客户交付",
    owner: "我",
    start: "2026-06-19",
    end: "2026-06-24",
    priority: "中",
    status: "待开始",
    note: "整理过程数据，拆成问题、动作、结果三段。"
  },
  {
    id: "seed-3",
    title: "自动化表格模板",
    module: "效率工具",
    owner: "我",
    start: "2026-07-01",
    end: "2026-07-12",
    priority: "高",
    status: "规划中",
    note: "先做最小可用版，减少手工重复录入。"
  }
];

let items = loadItems();
let viewMode = "week";
let anchorDate = new Date(today);
let activeModule = "全部";

const els = {
  form: document.querySelector("#quickAdd"),
  title: document.querySelector("#title"),
  module: document.querySelector("#module"),
  owner: document.querySelector("#owner"),
  start: document.querySelector("#start"),
  end: document.querySelector("#end"),
  priority: document.querySelector("#priority"),
  status: document.querySelector("#status"),
  note: document.querySelector("#note"),
  query: document.querySelector("#query"),
  moduleTabs: document.querySelector("#moduleTabs"),
  board: document.querySelector("#board"),
  rangeTitle: document.querySelector("#rangeTitle"),
  workspaceTitle: document.querySelector("#workspaceTitle"),
  viewChip: document.querySelector("#viewChip"),
  weekStrip: document.querySelector("#weekStrip"),
  metricTotal: document.querySelector("#metricTotal"),
  metricActive: document.querySelector("#metricActive"),
  metricDone: document.querySelector("#metricDone"),
  summaryText: document.querySelector("#summaryText"),
  cardTemplate: document.querySelector("#cardTemplate"),
  openAdd: document.querySelector("#openAdd"),
  closeAdd: document.querySelector("#closeAdd"),
  drawer: document.querySelector("#taskDrawer"),
  backdrop: document.querySelector("#drawerBackdrop")
};

els.start.value = formatDate(today);
els.end.value = formatDate(addDays(today, 2));

document.querySelectorAll("[data-view]").forEach((button) => {
  button.addEventListener("click", () => {
    viewMode = button.dataset.view;
    document.querySelectorAll("[data-view]").forEach((item) => item.classList.remove("active"));
    button.classList.add("active");
    render();
  });
});

document.querySelector("#prevRange").addEventListener("click", () => moveRange(-1));
document.querySelector("#nextRange").addEventListener("click", () => moveRange(1));
document.querySelector("#todayButton").addEventListener("click", () => {
  anchorDate = new Date(today);
  render();
});
els.query.addEventListener("input", render);
els.openAdd.addEventListener("click", openDrawer);
els.closeAdd.addEventListener("click", closeDrawer);
els.backdrop.addEventListener("click", closeDrawer);
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") closeDrawer();
});

els.form.addEventListener("submit", (event) => {
  event.preventDefault();
  if (!els.title.value.trim()) return;

  const nextItem = {
    id: crypto.randomUUID(),
    title: els.title.value.trim(),
    module: els.module.value.trim() || "未分组",
    owner: els.owner.value.trim() || "我",
    start: els.start.value,
    end: els.end.value < els.start.value ? els.start.value : els.end.value,
    priority: els.priority.value,
    status: els.status.value,
    note: els.note.value.trim()
  };

  saveItems([nextItem, ...items]);
  els.title.value = "";
  els.note.value = "";
  closeDrawer();
  render();
});

function loadItems() {
  try {
    const raw = localStorage.getItem(storageKey);
    return raw ? JSON.parse(raw) : seedItems;
  } catch {
    return seedItems;
  }
}

function saveItems(nextItems) {
  items = nextItems;
  localStorage.setItem(storageKey, JSON.stringify(items));
}

function formatDate(date) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function addDays(date, days) {
  const next = new Date(date);
  next.setDate(next.getDate() + days);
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
  if (viewMode === "week") return `${formatDate(range.start)} - ${formatDate(range.end)}`;
  if (viewMode === "month") return `${range.start.getFullYear()} 年 ${range.start.getMonth() + 1} 月`;
  return `${range.start.getFullYear()} 年 Q${Math.floor(range.start.getMonth() / 3) + 1}`;
}

function getViewName() {
  if (viewMode === "week") return "周排期";
  if (viewMode === "month") return "月排期";
  return "季度排期";
}

function getWorkspaceTitle(range) {
  if (viewMode === "week") return `本周工作`;
  if (viewMode === "month") return `${range.start.getMonth() + 1} 月工作`;
  return `Q${Math.floor(range.start.getMonth() / 3) + 1} 工作`;
}

function inRange(item, range) {
  const start = new Date(item.start);
  const end = new Date(item.end);
  return start <= range.end && end >= range.start;
}

function moveRange(direction) {
  const delta = viewMode === "week" ? 7 : viewMode === "month" ? 31 : 92;
  anchorDate = addDays(anchorDate, direction * delta);
  render();
}

function getVisibleItems(range) {
  const normalized = els.query.value.trim().toLowerCase();
  return items
    .filter((item) => inRange(item, range))
    .filter((item) => activeModule === "全部" || item.module === activeModule)
    .filter((item) => {
      if (!normalized) return true;
      return [item.title, item.module, item.owner, item.note, item.status]
        .join(" ")
        .toLowerCase()
        .includes(normalized);
    })
    .sort((a, b) => a.start.localeCompare(b.start));
}

function renderModules() {
  const modules = ["全部", ...new Set(items.map((item) => item.module))];
  if (!modules.includes(activeModule)) activeModule = "全部";
  els.moduleTabs.replaceChildren();
  modules.forEach((module) => {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = module;
    if (module === activeModule) button.classList.add("active");
    button.addEventListener("click", () => {
      activeModule = module;
      render();
    });
    els.moduleTabs.append(button);
  });
}

function renderBoard(visibleItems) {
  els.board.replaceChildren();
  if (visibleItems.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.innerHTML = "<strong>这个周期还没有排期</strong><span>点击右下角添加任务，它会自动进入当前周期视图。</span>";
    els.board.append(empty);
    return;
  }

  visibleItems.forEach((item) => {
    const card = els.cardTemplate.content.firstElementChild.cloneNode(true);
    card.querySelector("h2").textContent = item.title;
    const priority = card.querySelector(".priority");
    priority.textContent = item.priority;
    priority.classList.add(`priority-${item.priority}`);
    card.querySelector(".module-label").textContent = `# ${item.module}`;
    card.querySelector(".date-label").textContent = `${item.start} / ${item.end}`;
    card.querySelector(".owner-label").textContent = `负责人 ${item.owner}`;

    const statusSelect = card.querySelector(".status-select");
    statusSelect.value = item.status;
    statusSelect.addEventListener("change", () => updateItem(item.id, { status: statusSelect.value }));

    const note = card.querySelector(".note-editor textarea");
    note.value = item.note || "";
    note.addEventListener("input", () => updateItem(item.id, { note: note.value }));

    card.querySelector(".delete-button").addEventListener("click", () => {
      saveItems(items.filter((candidate) => candidate.id !== item.id));
      render();
    });

    els.board.append(card);
  });
}

function openDrawer() {
  els.drawer.classList.add("open");
  els.backdrop.classList.add("open");
  els.openAdd.classList.add("hidden");
  window.setTimeout(() => els.title.focus(), 180);
}

function closeDrawer() {
  els.drawer.classList.remove("open");
  els.backdrop.classList.remove("open");
  els.openAdd.classList.remove("hidden");
}

function renderWeekStrip(range) {
  els.weekStrip.replaceChildren();
  if (viewMode !== "week") {
    els.weekStrip.classList.add("muted");
    const span = document.createElement("span");
    span.textContent = viewMode === "month" ? "按国历自然月统计" : "按国历自然季度统计";
    els.weekStrip.append(span);
    return;
  }

  els.weekStrip.classList.remove("muted");
  const labels = ["一", "二", "三", "四", "五", "六", "日"];
  labels.forEach((label, index) => {
    const day = addDays(range.start, index);
    const item = document.createElement("span");
    item.className = formatDate(day) === formatDate(today) ? "today" : "";
    item.innerHTML = `<strong>周${label}</strong><em>${day.getMonth() + 1}/${day.getDate()}</em>`;
    els.weekStrip.append(item);
  });
}

function updateItem(id, patch) {
  saveItems(items.map((item) => (item.id === id ? { ...item, ...patch } : item)));
  renderSummary(getVisibleItems(getRange()));
}

function renderSummary(visibleItems) {
  const done = visibleItems.filter((item) => item.status === "已完成").length;
  const active = visibleItems.filter((item) => item.status === "推进中").length;
  const modulesInView = [...new Set(visibleItems.map((item) => item.module))];
  const high = visibleItems.filter((item) => item.priority === "高");

  els.metricTotal.textContent = visibleItems.length;
  els.metricActive.textContent = active;
  els.metricDone.textContent = done;
  els.summaryText.textContent =
    visibleItems.length === 0
      ? "当前周期暂无排期。可以先添加关键工作，再基于模块生成总结。"
      : `本周期共安排 ${visibleItems.length} 项工作，覆盖 ${modulesInView.join("、")}。其中 ${active} 项正在推进，${done} 项已完成。重点关注 ${high.map((item) => item.title).join("、") || "常规事项"}。`;
}

function render() {
  const range = getRange();
  const visibleItems = getVisibleItems(range);
  els.rangeTitle.textContent = getRangeTitle(range);
  els.workspaceTitle.textContent = getWorkspaceTitle(range);
  els.viewChip.textContent = getViewName();
  renderWeekStrip(range);
  renderModules();
  renderSummary(visibleItems);
  renderBoard(visibleItems);
}

render();
