# Android ↔ iOS UI Alignment Report

> **日期**：2026-07-11  
> **版本**：Android v1.4.1 / Phase 1.4  
> **设备**：Xiaomi M2105K81AC (Android 13)

---

## 页面逐项对照

### 1. Dashboard（看板 ↔ 首页）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 页面结构 | 标题 + 周期选择 + 快捷入口 + 任务卡片 | 标题 + 日期 + 快捷卡片 + 今日/最近任务 | ✅ |
| 快捷入口 | 今日/待办入口 | 今日/待办/统计 三卡片 | ✅ |
| 信息密度 | 高 | 中高 | ✅ |
| Top Bar | NavigationView 标题 | 无 TopAppBar，LazyColumn 内 Row | 🟡 待统一 |
| 空状态 | 有 | "暂无任务" + 引导文案 | ✅ |

**差异**：Android 缺少周期选择器（周/月/季度/全览），当前硬编码全览。
**修复**：Phase 2 实现真实过滤逻辑。

---

### 2. Todo（待办列表）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 搜索 | 有 | ✅ 标题/模块/备注模糊搜索 | ✅ |
| 状态过滤 | 全部/未完成/已完成 | 全部/未完成/已完成 | ✅ |
| 模块筛选 | 有（含计数） | ✅ distinct module + FilterChip | ✅ |
| 分组 | 已逾期/今天/明天/本周/稍后 | 已逾期/今天/明天/本周稍后/稍后 | ✅ |
| 逾期样式 | 红色警告 | `SeqraColors.danger` 红色 | ✅ |
| Task Card | 统一卡片 | ✅ `SeqraTaskCard` | ✅ |

**差异**：无。
**结论**：✅ 对齐完成。

---

### 3. Settings（设置）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 分组结构 | 配对/同步/数据/通用 | 配对/任务同步/数据/通用 | ✅ |
| 配对电脑 | IP+端口+状态+测试 | ✅ PairedComputerCard | ✅ |
| 拉取/推送 | 按钮 | ✅ SettingsActionRow | ✅ |
| 回收站 | 列表页 | ✅ 进入 RecycleBinScreen | ✅ |
| 关于 | 版本信息 | ✅ "Seqra Android v1.4.1" | ✅ |
| 外观设置 | 浅色/深色切换 | 占位：跟随系统 | 🟡 Phase 2 |

---

### 4. Task Detail（任务详情）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 完整信息展示 | 所有字段 | ✅ 标题/模块/负责人/日期/状态/优先级/备注 | ✅ |
| 快速编辑 | 状态 chips + 便签 | ✅ FilterChip + OutlinedTextField | ✅ |
| 编辑按钮 | 有 | ✅ IconButton (Edit) | ✅ |
| 删除按钮 | 有 | ✅ IconButton (Delete) | ✅ |
| 状态胶囊 | `StatusPill` | ✅ `StatusPill` (共享组件) | ✅ |

---

### 5. Task Editor（任务编辑）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 标题 | TextField | ✅ OutlinedTextField | ✅ |
| 模块 | Picker | OutlinedTextField（手动输入） | 🟡 缺少下拉选择 |
| 日期 | DatePicker | ✅ Material3 DatePickerDialog | ✅ |
| 优先级 | Chip 组 | ✅ FilterChip | ✅ |
| 状态 | Chip 组 | ✅ FilterChip | ✅ |
| 便签颜色 | 6 色 grid | ✅ 7 色 FilterChip | ✅ |
| 便签 | 多行 TextField | ✅ OutlinedTextField | ✅ |

**差异**：模块字段为手动输入而非下拉选择（缺少 modules 数据源）。
**修复**：Phase 2 拉取 modules 后改为 ExposedDropdownMenu。

---

### 6. Today（今日任务）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 页面结构 | TopAppBar + 列表 | ✅ Scaffold + SeqraTopBar | ✅ |
| 空状态 | 有 | ✅ "今日暂无任务" | ✅ |
| 添加入口 | "+" 按钮 | ✅ IconButton | ✅ |
| 卡片 | 统一卡片 | ✅ SeqraTaskCard | ✅ |

---

### 7. Summary（统计）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 统计卡片 | 有 | ✅ SeqraStatCard | ✅ |
| 最近完成 | 有 | ✅ SeqraPanel + AssistChip | ✅ |
| 周/月统计 | 有 | ✅ 本地计算 | ✅ |
| TopAppBar | 统一 | ✅ SeqraTopBar | ✅ |

---

### 8. Sync（同步）

| 维度 | iOS | Android 当前 | 状态 |
|------|-----|-------------|------|
| 连接状态 | 大标题 + 颜色 | ✅ 彩色状态文字 | ✅ |
| 待推送计数 | 有 | ✅ "待推送 N 项" | ✅ |
| 拉取/推送按钮 | 有 | ✅ Button × 2 | ✅ |
| TopAppBar | 统一 | ✅ SeqraTopBar | ✅ |

---

## 组件对齐总结

| 组件 | iOS | Android Phase 1.4 | 状态 |
|------|-----|-------------------|------|
| Task Card | 统一卡片 | ✅ SeqraTaskCard | ✅ |
| Status Pill | 胶囊 | ✅ StatusPill | ✅ |
| Panel | Flat Glass | ✅ SeqraPanel | ✅ |
| Action Row | 设置行 | ✅ SettingsActionRow | ✅ |
| Top Bar | 统一导航 | ✅ SeqraTopBar (新) | ✅ |
| Quick Action Card | Dashboard | ✅ SeqraQuickActionCard (新) | ✅ |
| Stat Card | Summary | ✅ SeqraStatCard (新) | ✅ |

---

## 修复内容（Phase 1.4 完成）

| 页面 | 修复项 |
|------|--------|
| TodayScreen | TopAppBar → SeqraTopBar |
| SummaryScreen | TopAppBar → SeqraTopBar + StatCard → SeqraStatCard + Card → SeqraPanel |
| SyncScreen | TopAppBar → SeqraTopBar + raw dp → SeqraSpacing |
| TaskEditorScreen | TopAppBar → SeqraTopBar + raw dp → SeqraSpacing |
| RecycleBinScreen | TopAppBar → SeqraTopBar + Card → SeqraPanel + raw dp → SeqraSpacing |
| DashboardScreen | QuickActionCard → SeqraQuickActionCard + raw dp → SeqraSpacing |

---

## 已知差距（Phase 2）

| 项目 | 影响 |
|------|------|
| 看板周期过滤 | 当前全览模式，无周/月/季度过滤 |
| 模块下拉选择 | 编辑器模块为手动输入 |
| 深色模式切换 | 当前仅跟随系统 |
| 导入导出 | 占位 |
| 冲突解决 UI | 只读列表 |
| 通知 | 骨架已完成，未接入 WorkManager |
