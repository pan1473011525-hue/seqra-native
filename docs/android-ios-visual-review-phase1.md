# Android ↔ iOS Visual Review — Phase 1

> **日期**：2026-07-11  
> **版本**：Android v1.4.1  
> **基准**：iOS 当前版本、android-ui-design-spec.md

---

## 逐页差异报告

### 1. Dashboard（看板）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView 固定标题 | `LazyColumn` 无 `Scaffold`，标题 Row 随内容滚动 | 🔴 标题和"+"按钮会滚出屏幕 | 包裹 `Scaffold` + `SeqraTopBar` | **P0** |
| **滚动区域** | 仅任务列表滚动 | 整页 LazyColumn（包括标题/快捷卡片） | 🔴 违反 Shell 规范 §2.2 | 标题固定，内容区 LazyColumn | **P0** |
| **快捷卡片** | 固定位置不滚动 | 在 LazyColumn 的 item 中 | 🟡 信息密度正确但滚动行为不对 | 移到 Scaffold 外部或固定在 TopBar 下方 | P1 |
| **空状态** | 居中展示 | `padding(vertical = SeqraSpacing.xl)` | ✅ 正确 | — | — |
| **卡片** | `SeqraTaskCard` | ✅ 正确 | ✅ | — | — |

**修复方式**：Dashboard → 增加 `Scaffold(topBar = SeqraTopBar("序格"))`，将 header + 快捷卡片放入固定区域，仅任务列表使用 LazyColumn。

---

### 2. Todo（待办）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView 固定标题 | `LazyColumn` 无 `Scaffold` | 🔴 搜索框、筛选 Chip 随内容滚动消失 | 包裹 `Scaffold` + `SeqraTopBar("待办")` | **P0** |
| **搜索框** | 固定顶部 | 在 LazyColumn item 中 | 🔴 滚动后搜索框消失 | 移到 Scaffold 上方固定区域 | **P0** |
| **状态筛选** | 固定 | 同上 | 🔴 滚动后消失 | 移到固定区域 | P1 |
| **模块筛选** | 固定 | 同上 | 🔴 滚动后消失 | 移到固定区域 | P1 |
| **任务列表** | 仅此区域滚动 | 全部滚动 | 🔴 | 仅分组+卡片用 LazyColumn | P1 |
| **卡片** | `SeqraTaskCard` | ✅ 正确 | ✅ | — | — |

**修复方式**：Todo → 增加 `Scaffold(topBar = SeqraTopBar("待办"))`，搜索框+筛选 Chip 放入 `Column` 固定区域，分组+卡片放入 `LazyColumn`。

---

### 3. Task Detail（任务详情）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | Sheet/Navigation | `Column` + `verticalScroll`，无 `Scaffold` | 🔴 返回按钮在滚动区域内 | 包裹 `Scaffold` + `SeqraTopBar("任务详情", onBack)` | **P0** |
| **返回按钮** | TopAppBar 固定 | 自定义 Row 内 IconButton | 🟡 应使用 SeqraTopBar | 替换为 SeqraTopBar | P1 |
| **编辑/删除按钮** | TopAppBar actions | 自定义 Row 内 IconButton | 🟡 应放入 SeqraTopBar actions | 移入 SeqraTopBar actions | P1 |
| **快速编辑** | 底部固定或不滚动 | 在 scrollable Column 内 | 🟡 iOS 常将操作区固定在底部 | 保留当前实现（低优先级） | P2 |

**修复方式**：TaskDetail → 包裹 `Scaffold(topBar = SeqraTopBar(...))`，将返回/编辑/删除按钮移入 TopAppBar。

---

### 4. Task Editor（任务编辑）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView | `Scaffold` + `SeqraTopBar` | ✅ 正确 | — | — |
| **滚动** | `verticalScroll` | ✅ 正确 | ✅ | — | — |
| **保存按钮** | 底部固定 | 在滚动内容末尾 | 🟡 iOS 常将保存固定在底部 | 低优先级（功能无问题） | P3 |
| **间距** | 8pt 系统 | `SeqraSpacing.md` | ✅ | — | — |
| **颜色** | Token | ✅ | ✅ | — | — |

**状态**：✅ 已对齐。唯一可优化项是保存按钮固定在底部，但不影响功能。

---

### 5. Settings（设置）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView 标题 | `Column` 内 `LazyColumn`，无 `Scaffold` | 🟡 无 TopAppBar（一级页面允许） | 当前 Tab 页面不需要 TopAppBar | — |
| **分组** | 配对/同步/数据/通用 | ✅ 正确 | ✅ | — | — |
| **行组件** | 统一 Row | `SettingsActionRow` | ✅ | — | — |
| **面板** | Flat Glass | `SeqraPanel` | ✅ | — | — |
| **颜色** | Token | ✅ | ✅ | — | — |

**状态**：✅ 已对齐。Settings 作为一级 Tab 页面不需要返回按钮。

---

### 6. Today（今日任务）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView | `Scaffold` + `SeqraTopBar` | ✅ 正确 | — | — |
| **空状态** | 居中提示 | ✅ 正确 | ✅ | — | — |
| **卡片** | `SeqraTaskCard` | ✅ 正确 | ✅ | — | — |

**状态**：✅ 完全对齐。

---

### 7. Summary（任务统计）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView | `Scaffold` + `SeqraTopBar` | ✅ 正确 | — | — |
| **统计卡片** | 网格布局 | `SeqraStatCard` + `Row` | ✅ | — | — |
| **最近完成** | 列表 | `SeqraPanel` + `AssistChip` | ✅ | — | — |

**状态**：✅ 完全对齐。

---

### 8. Sync（同步）

| 维度 | iOS 行为 | Android 当前 | 差异 | 修复建议 | 优先级 |
|------|----------|-------------|------|----------|--------|
| **Shell** | NavigationView | `Scaffold` + `SeqraTopBar` | ✅ 正确 | — | — |
| **状态卡片** | 居中展示 | `SeqraPanel` | ✅ | — | — |
| **按钮** | 双按钮横排 | `Button` × 2 | ✅ | — | — |
| **间距** | Token | ✅ | ✅ | — | — |

**状态**：✅ 完全对齐。

---

## 优先级汇总

| 优先级 | 页面 | 问题数 | 描述 |
|--------|------|--------|------|
| **P0** | Dashboard | 2 | 无 Scaffold，标题/快捷卡片随内容滚动 |
| **P0** | Todo | 1 | 无 Scaffold，搜索/筛选随内容滚动 |
| **P0** | TaskDetail | 1 | 无 Scaffold，返回按钮随内容滚动 |
| P1 | TaskDetail | 2 | 自定义 Row 替代 SeqraTopBar |
| P3 | TaskEditor | 1 | 保存按钮在滚动末尾（功能无问题） |

---

## 已对齐页面

| 页面 | 状态 |
|------|------|
| Today | ✅ |
| Summary | ✅ |
| Sync | ✅ |
| Settings | ✅ (Tab 页面) |
| TaskEditor | ✅ (仅 P3 优化项) |

---

## 修复顺序

1. **P0-1**：Dashboard → 增加 Scaffold + SeqraTopBar，标题区固定
2. **P0-2**：Todo → 增加 Scaffold + SeqraTopBar，搜索/筛选区固定
3. **P0-3**：TaskDetail → 增加 Scaffold + SeqraTopBar，按钮移入 actions
4. **P1**：TaskDetail 按钮标准化
