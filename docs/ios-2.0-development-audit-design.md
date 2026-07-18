# iOS 2.0 开发审计和设计报告

> **审计日期**：2026-07-18
> **审计对象**：iOS 端 Seqra 1.5.1（`ios/Seqra-iOS/`，`MARKETING_VERSION = 1.5.1`，见 `ios/Seqra-iOS/Seqra-iOS.xcodeproj/project.pbxproj`）
> **对比基准**：macOS 端 Seqra 2.0.0 现网实现（`native-mac/Seqra/`）+ `docs/Seqra-2.0-*.md` 系列文档 + 已冻结的 2.0 产品决策（优先级最高）
> **审计性质**：只读分析。除本报告外未修改任何文件。
> **证据约定**：所有现状论断均给出 `文件:行号`；行号以审计当日工作区代码为准。未能从代码确认的事项标注"未验证/待确认"。

---

## 1. iOS 1.5.1 现状盘点

### 1.1 页面体系

iOS 1.5.1 采用自绘底部浮动 Tab 栏（`LiquidFlatTabBar`，`ios/Seqra-iOS/Seqra-iOS/ContentView.swift:1810`），共 5 个 Tab，由 `AppTab` 枚举定义（`ContentView.swift:3715-3741`）：

| Tab | 实现 | 说明 |
|------|------|------|
| 看板 board | `BoardScreen`（`ContentView.swift:927`） | 周期任务列表，周/月/季度/全览四档 `BoardPeriod`（`ContentView.swift:3743`），未完成/已完成筛选（`ContentView.swift:3855`），滑动删除 |
| 今日 today | `TodayScreen`（`ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift:5`） | 按"天"切换日期（`TodayScreen.swift:126-179`）；今日重点（上限 3 项，`TodayScreen.swift:76`）、今日任务、已完成、本周推进四个区块（`TodayScreen.swift:52-58`） |
| 待办 todo | `TodoScreen`（`ContentView.swift:1065`） | 全部未完成根任务，按 deadline 分组（`DeadlineGroup`，`ContentView.swift:3941-3969`：已逾期/今天/明天/本周稍后/以后） |
| 空间 space | `MobileSpaceScreen`（`ios/Seqra-iOS/Seqra-iOS/SpaceScreen.swift:4`） | 空间→分支列表观察器，支持新建空间、新建分支、连接已有任务（`SpaceScreen.swift:73-90`） |
| 设置 settings | `SettingsScreen`（`ContentView.swift:1173`） | 配对/拉取/推送、同步冲突、回收站、外观、通知、关于 |

叠加层页面（sheet / navigationDestination）：

- 任务详情 `TaskDetailView`（`ContentView.swift:2212`）：hero 卡 + 指标网格 + 项目上下文 + 任务步骤（Step）+ 状态快捷切换 + 便签（`ContentView.swift:2255-2262`）。
- 任务编辑 `TaskEditorView`（`ContentView.swift:3385`）：模块分类为**硬编码五项**（"内容生产/客户交付/效率工具/运营管理/个人事务"，`ContentView.swift:3406`），另有项目/项目分支归属选择（`ContentView.swift:3445-3475`）。
- 回收站 `RecycleBinScreen`（`ContentView.swift:1392`）：仅支持**查看 + 滑动恢复**（`ContentView.swift:1405-1412`），无"彻底删除"、无"清空回收站"。
- 同步冲突 `ConflictResolutionScreen`（`ContentView.swift:1437`）+ 字段级 diff（`conflictDiffRows`，`ContentView.swift:4157-4180`）。
- 通知设置 `NotificationSettingsScreen`（`ContentView.swift:1646`）、关于 `AboutScreen`（`ContentView.swift:1737`）、扫码 `QRScannerView`（`ios/Seqra-iOS/Seqra-iOS/Scanner/QRScannerView.swift:4`）。
- `SummaryScreen`（`ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift:6`）：周/月/季/年总结 + 复制汇报文本/表格。**当前已无任何入口引用**（全工程 grep 仅命中其自身文件），属于遗留死代码；其汇报生成能力在 mac 2.0 中已迁移至 Data 页（`native-mac/Seqra/DataPage.swift:8`）。

mac 2.0 对照：侧栏路由为 今日/周期/任务/空间/数据/回收站 六页（`native-mac/Seqra/AppState.swift:4-10`），右侧常驻 Context Panel 检查器（`native-mac/Seqra/ContextPanelView.swift`）。

### 1.2 数据模型与存储机制

**存储 = SwiftData（默认 store）+ 三类旁路持久化**，入口在 `SeqraApp`（`ios/Seqra-iOS/Seqra-iOS/SeqraApp.swift:14-18`），注册 `TaskItem / SpaceItem / SpaceModuleItem` 三个 `@Model`；升级前做文件级快照备份（`StorageMigrationSafety.swift:12-48`，目标版本号 3，`StorageMigrationSafety.swift:10`）。

核心模型（`ios/Seqra-iOS/Seqra-iOS/Models/TaskModels.swift`）：

- `TaskItem`（`TaskModels.swift:6-134`）：含 `spaceID / spaceModuleID / parentTaskID / stepOrder`（`TaskModels.swift:28-32`），2.0 归属字段已具备；**无 `cycleID` 字段**；同时**仍保留旧扁平 `module: String` 字段**（`TaskModels.swift:10`），且编辑器、卡片、通知、汇报文本全面消费它（`ContentView.swift:2175`、`ContentView.swift:3406`、`NotificationScheduler.swift:114`、`SummaryScreen.swift:360`）。
- 状态四值 `TaskStatus`：待开始/规划中/推进中/已完成（`TaskModels.swift:198-203`），与 mac 2.0 枚举完全一致（`native-mac/Seqra/PlannerModels.swift:84-91`）。
- 优先级三值 `TaskPriority`：高/中/低（`TaskModels.swift:192-196`），与 mac 一致（`PlannerModels.swift:76-82`）。
- 软删除：`deletedAt` + `markDeleted()`（`TaskModels.swift:20, 124-133`）。
- 同步状态机：`TaskSyncStatus` 五态（synced/pending_create/pending_update/pending_delete/conflict，`TaskModels.swift:205-211`）。
- `SpaceItem / SpaceModuleItem`（`ios/Seqra-iOS/Seqra-iOS/Models/SpaceModels.swift:6, 33`）：空间 → 一层分支，注释明确"避免退化成无限项目树"（`SpaceModels.swift:31`）。

旁路持久化（均是技术债，注释自述为过渡方案）：

| 存储 | 机制 | 证据 |
|------|------|------|
| 今日重点 placements | Documents 下 JSON 文件，**非 SwiftData**；注释："Codable struct — not a SwiftData @Model to avoid auto-discovery migration issues. Will be promoted to @Model when the migration path is resolved." | `Models/DailyBoardModels.swift:7-9`、`Network/DailyPlacementStore.swift:5-13` |
| 今日重点变更队列 | JSON 文件 FIFO 队列（add/remove/reorder） | `Network/DailyPlacementMutationStore.swift:31-38` |
| 空间/分支待推送队列 | JSON 文件 | `Network/WorkspaceMutationStore.swift:18-25` |
| 待更新/待删除/冲突快照 + 拉取缓存 | UserDefaults 内嵌 JSON | `ContentView.swift:4344-4443`、`Network/PendingDeleteQueue.swift:76-104` |

mac 2.0 对照：单一 SQLite（schema v4，`native-mac/Seqra/Data/SQLiteDatabase.swift:307`），tasks 表**已无 `module` 列**，含 `space_id / space_module_id / cycle_id / parent_task_id / step_order`（`SQLiteDatabase.swift:162-189`），并用触发器在写入时校验分支存在性、Step 仅一层（`SQLiteDatabase.swift:438-473`）。

### 1.3 同步机制

- 架构：iOS 是**纯客户端**，经 LAN HTTP 连桌面端拉起的 Node 同步服务器。配对 = 扫二维码 → `POST /api/v1/pairing/verify`（`Network/PairingService.swift:28-84`）；健康检查 `GET /health`（`Network/SyncService.swift:344-359`）。
- 拉取：`GET /api/v1/tasks?includeDeleted=1`（`SyncService.swift:115`），同一响应内顺带解析 `daily_task_placements` 与旧 `modules` 列表（`SyncService.swift:141-162`）；另有 `GET /api/v1/spaces`、`GET /api/v1/space-modules`（`SyncService.swift:172-180`）。
- 推送：`POST /api/v1/sync/push`，body 含 tasks + spaces + spaceModules + `syncProtocolVersion: 2`（`SyncService.swift:379-387`）。mac 端同为协议版本 2（`native-mac/Seqra/Data/ServerConnectionService.swift:6`）。
- 今日重点写路径：`POST/DELETE /api/v1/daily-task-placements`、`PATCH .../reorder`，本地先写 JSON 队列再 FIFO 冲刷（`SyncService.swift:192-341`）。
- 冲突处理：版本冲突 → 本地标记 conflict + 远端快照，UI 提供"保留手机/保留电脑"（`ContentView.swift:407-433, 550-623`）。
- **高风险点**：手动拉取执行 `replaceLocalTasksFromDesktop`——**先全量删除本地任务再逐条重建**（`SyncService.swift:441-463`），本地未推送修改仅靠 UserDefaults 快照队列兜底。
- **静默失败面**：全工程大量 `try? modelContext.save()` 吞错（如 `SyncService.swift:436, 458, 510`、`ContentView.swift:649, 660, 679, 4510, 4566, 4625`）；JSON 队列写入失败仅打日志（`DailyPlacementStore.swift:52`、`DailyPlacementMutationStore.swift:99`）。仅编辑器保存路径有显式错误提示（`ContentView.swift:3596-3605`）。

mac 2.0 对照：mac 本体是单机 SQLite 应用，同步为**休眠状态的外挂 Node 服务**（`SettingsView.swift:914-975` 以 `node src/index.js` 拉起，端口 3100，资源目录 `sync-server` 或回退 `~/Documents/工作快速排期/server`）；mac 自己也以客户端方式访问同一批 `/api/v1/*` 端点（`ServerConnectionService.swift:185-300`）。

### 1.4 组件 / 主题体系

- 设计 token 集中在 `SeqraIOSPalette`（`ios/Seqra-iOS/Seqra-iOS/SeqraIOSTheme.swift:4-173`）：自适应明暗、玻璃拟态卡片、渐变按钮/Tab 栏；支持跟随系统/浅色/深色三档（`ContentView.swift:3911-3939`）。
- 语义色（单点函数）：状态色 `statusColor`（`ContentView.swift:4190-4197`：待开始=灰、规划中=蓝、推进中=橙、已完成=绿）；优先级色 `priorityColor`（`ContentView.swift:4182-4188`：高=红、中=橙、低=绿）。与 mac 2.0 语义一致（`native-mac/Seqra/SeqraTheme.swift:112-129`），但 mac 推进中/中优先级用词为"黄"（warning #F5A623），iOS 命名 orange——色相接近，语义可对齐。
- **语义色存在第二处私有实现**：`AddToDailyBoardSheet.StatusPillColor`（`AddToDailyBoardSheet.swift:175-183`）中 推进中=蓝、规划中=橙，**与全局语义相反**，违反"状态四色全局单点"决策。
- 共享组件：`TaskCard`（`ContentView.swift:2103`，卡片元信息行仍展示旧 `module` 字段，`ContentView.swift:2175`）、`SwipeActionRow`（`ios/Seqra-iOS/Seqra-iOS/SwipeActionRow.swift:5`）、`StatusPill`（`ContentView.swift:3013`）、编辑器组件族（`ContentView.swift:2643-2994`）。

---

## 2. 与 2.0 冻结决策的差距分析

判定口径：**已有** = 行为与语义均符合；**部分有** = 有实现但语义/完整性有缺口；**没有** = 缺失。

### 决策 1：数据模型 Space → Branch（space_modules）→ Task，旧 module 字段删除 —— **部分有**

| 项 | 状态 | 证据 |
|----|------|------|
| Task 含 spaceID/spaceModuleID/parentTaskID/stepOrder | ✅ 已有 | `TaskModels.swift:28-32` |
| Task 含 cycleID | ❌ 没有 | `TaskModels.swift:7-32` 无该字段（mac 有，`PlannerModels.swift:170`） |
| Space/Branch 实体 | ✅ 已有 | `SpaceModels.swift:6, 33` |
| 子任务只在详情语境出现 | ✅ 已有 | 列表统一过滤 `parentTaskID == nil`（`ContentView.swift:245-247`），Step 仅在 `TaskDetailView.stepsBlock`（`ContentView.swift:2357-2418`） |
| 旧 `module` 扁平字段删除 | ❌ 没有 | 字段仍在（`TaskModels.swift:10`），编辑器硬编码五分类（`ContentView.swift:3406`），卡片/通知/搜索/汇报均消费（`ContentView.swift:2175`、`NotificationScheduler.swift:114`、`ContentView.swift:277`、`SummaryScreen.swift:360, 391, 400`） |

### 决策 2：周期按起止日期自然派生，周/月/季三档甘特，按状态着色，可筛选 —— **部分有**

- 派生逻辑已有且与 mac 同源同算法（iOS `BoardPeriod.contains/dateRange`，`ContentView.swift:3781-3816`；mac `CycleDerivation.swift:51-82`）。iOS 本就不打标，符合"非手动打标"。
- 三档视图已有（看板周/月/季度，`ContentView.swift:3743-3756`），另有"全览"档。
- ❌ **无甘特图**：看板是纯卡片列表（`ContentView.swift:958-1008`）；mac Cycle 页为统一甘特时间轴、甘特条按推进状态着色（`native-mac/Seqra/CyclePage.swift:284-287, 547-551`）。
- ✅ 完成筛选已有（`BoardCompletionFilter`，`ContentView.swift:3855-3872`）。
- 差异细节：mac 周期视图三档（周/月/季度），iOS 多一个"全览"；mac 有"回到本期"锚点导航（`CycleDerivation.swift:74-81`），iOS 看板无周期前后导航（仅 TodayScreen 按天翻页）。

### 决策 3：状态四色 / 优先级三色全局单点 —— **部分有**

- 全局函数语义正确（`ContentView.swift:4182-4197`）。
- ❌ 存在违反单点的私有映射：`AddToDailyBoardSheet.swift:175-183`（推进中/规划中颜色对调）。注：iOS "推进中=orange" 与 mac "推进中=黄（warning）"色值接近但不完全同源，建议 2.0 统一 token 命名与色值。

### 决策 4：今日页按天切换、今日重点按天隔离、hero 大卡等大、废除时间线 —— **部分有**

| 项 | 状态 | 证据 |
|----|------|------|
| 按"天"切换 | ✅ 已有 | `TodayScreen.swift:126-179` |
| 今日重点按天隔离 | ✅ 已有 | placements 按 `yyyy-MM-dd` 存取（`TodayScreen.swift:15-32`、`DailyPlacementStore.swift:33-37`） |
| 今日时间线废除 | ✅ 已有 | 全工程无时间线区块 |
| hero 大卡（多个重点等大） | ❌ 没有 | 重点卡片复用普通 `TaskCard(density: .todo)`（`TodayScreen.swift:222`）；mac 为统一规格 hero 大卡（`native-mac/Seqra/TodayPage.swift:158-210`） |
| 重点任务不在"今日任务"重复出现 | ❌ 没有 | iOS "今日任务"按日期重叠自动归入（`TodayScreen.swift:320-327`），未排除已设重点的任务；mac v2-3 已去重（`TodayPage.swift:335`） |
| 重点数量上限 | ⚠️ 分歧 | iOS 硬性上限 3（`TodayScreen.swift:76`、`AddToDailyBoardSheet.swift:87`）；mac 无上限（未在 `TodayPage`/`PlannerStore` 检到限制，grep 未命中） |

### 决策 5：回收站可查看/恢复/彻底删除 —— **部分有**

- ✅ 查看 + 恢复：`RecycleBinScreen`（`ContentView.swift:1392-1431`），恢复走 `restoreTaskForPush`（`ContentView.swift:4514-4568`）。
- ❌ 无"彻底删除"、无"清空回收站"；mac 有单项彻底删除 + 清空 + 15 天自动清理（`native-mac/Seqra/TrashPage.swift:38-56, 106-116`、`PlannerStore.swift:23, 744-753`）。
- ❌ 无保留期概念（iOS 软删除任务无限期保留在本地与 tombstone 队列中）。

### 决策 6：mac 为唯一产品源，同步协议专项分析 —— **存在实质协议漂移**

三方 schema 现状：

| 层 | tasks 表 `module` 列 | 证据 |
|----|----------------------|------|
| mac 原生 SQLite v4（产品源） | **已删除**（另有 space_id/space_module_id/cycle_id，含写入校验触发器） | `SQLiteDatabase.swift:162-189, 307, 438-473` |
| Node 同步服务器 schema v4（LAN 中枢） | **仍存在** `module TEXT NOT NULL`，另有遗留 `modules` 表 | `server/src/schema.js:51, 65`（`SCHEMA_VERSION = 4`，`schema.js:3`） |
| iOS SwiftData + DTO | 仍存在 `module` 且为业务必填 | `TaskModels.swift:10`、`SyncService.swift:11, 633` |

结论与含义：

1. **iOS ↔ 服务器能同步，但与 mac 2.0 产品模型已不同构**。mac 端 DTO 虽仍解码 `module`（`native-mac/Seqra/Data/DatabaseModels.swift:236`），但映射进 `PlannerTask` 时直接丢弃（`DatabaseModels.swift:200-214` 无 module 映射，模型亦无此字段）——iOS 推送的 module 值对 mac 不可见，反向 mac 数据到 iOS 时 module 只能依赖服务器残留值或默认值，属于静默语义丢失。
2. mac 侧同步整体处于**休眠/外挂**状态（Node 进程按需拉起，`SettingsView.swift:914-975`），服务器 schema 演进（含 module 列去留、cycle_id 是否上协议）**未验证/待确认**，需与 mac 端维护者冻结协议 v3 方案。
3. iOS 尚无 cycleID 字段，协议层 `ServerTaskDTO` 也无 `cycle_id`（`SyncService.swift:7-29`）；mac 已持久化 `tasks.cycle_id`（`SQLiteDatabase.swift:174`）。周期虽为派生语义，但 cycle_id 是否纳入同步载荷是开放问题（见第 5 章）。
4. 双向同步的冲突语义（版本号 + 快照 diff）两端已对齐（协议版本均为 2），这是可保留的资产。

### 决策 7：写入路径完整性验证（mac 列错位教训）—— **iOS 存在同类隐患**

- iOS 写入面比 mac 更分散：SwiftData + 2 个 JSON 文件 + 4 组 UserDefaults 键（见 1.2 表）。`try?` 吞错点 10+ 处（1.3 列举），JSON 写失败仅 `print`（`DailyPlacementStore.swift:51-54`）。
- 拉取全量重建（`SyncService.swift:441-463`）若中途失败，可能出现"本地已删空、远端未插入完整"的中间态；成功后仅以 `visibleLocal` 计数上报（`SyncService.swift:459-462`），无逐字段校验。
- 2.0 改造必须把"写入后读回验证 + 失败显式上报"作为数据层验收标准（对应 mac 触发器校验思路，`SQLiteDatabase.swift:438-473`）。

---

## 3. iOS 2.0 设计方向

原则：**产品语义 100% 对齐 mac 2.0，形态不照搬三栏**。mac 的"侧栏 + 内容 + Context Panel"在手机上映射为"底部 Tab + 全屏页 + 全屏任务详情"。

### 3.1 导航结构建议

保留自绘 `LiquidFlatTabBar` 视觉资产，Tab 由 5 个调整为 5 个新语义位：

| 新 Tab | 对应 mac 路由 | 由现状改造 |
|---------|---------------|-----------|
| 今日 | today | `TodayScreen` 升级（hero 大卡、去重） |
| 周期 | cycle | 新建 `CycleScreen`（甘特）；现 `BoardScreen` 的周期列表能力降级为周期页的"列表/甘特"切换之一或并入任务页 |
| 任务 | task | `TodoScreen` 升级为全量任务页：状态分组（规划中→推进中→待开始→已完成折叠，对齐 `native-mac/Seqra/TaskPage.swift:13-16`） |
| 空间 | space | `MobileSpaceScreen` 延续，补任务行状态/优先级语义 |
| 我的 | settings + data + trash | 设置项不变；**数据页**（统计 + 周期汇报，对齐 `DataPage.swift`）与**回收站**（补彻底删除）作为"我的"下的入口，回收站也可提为顶级入口待评审 |

说明：mac 的"数据"页能力（统计卡、状态分布、空间进度、周期汇报）在手机上建议作为"我的→数据/汇报"二级页，避免 6 个 Tab；`SummaryScreen` 的复制汇报能力迁移至此并重写（现已是死代码，见 1.1）。

### 3.2 页面级设计要点

**今日页（TodayScreen 改造）**
- 今日重点卡升级为 hero 大卡：等大多卡，优先级色圆环 + 标题两行 + 空间/分支 chip + 状态胶囊 + 日期/逾期元信息（参照 `TodayPage.swift:158-268` 的信息层级，宽度改全宽纵向堆叠）。
- "今日任务"列表排除已是重点的任务（对齐 mac v2-3）。
- 重点上限：建议与 mac 对齐**取消硬上限 3**，改为"超过 3 个时折叠为横向滑动卡片组"；若产品决定保留上限，需回写 mac 端保持一致（开放问题，见第 5 章）。
- 保留按天切换、`AddToDailyBoardSheet` 选择流程；修复其私有状态色映射。

**周期页（新建 CycleScreen）**
- 小屏甘特取舍：**周视图 = 7 列完整甘特**（甘特条按状态四色、支持全部/未完成/已完成筛选，直接移植 mac `GanttStatusFilter` 语义）；**月/季度视图默认降级为"热力日历 + 当日任务列表"或按周压缩的迷你甘特**，横滑查看完整时间轴作为可选交互。
- 顶部控制：三档 segmented + 上一期/下一期/回到本期（复用与 mac 同源的派生算法，抽成共享 `CycleDerivation`）。
- 不引入周期打标 UI（周期纯派生）。

**任务页（TodoScreen 改造）**
- 分组改状态分组（对齐 mac TaskPage），已完成默认折叠；组内优先级高→低、同级按截止。
- 任务行 chip 由旧 module 改为 **空间/分支名**；搜索/筛选维度同步替换。
- 右键菜单对应移动端长按菜单：设为/取消今日重点、编辑、移到回收站（对齐 `TaskPage.swift:5-6`）。

**空间页（MobileSpaceScreen 延续）**
- 维持"列表观察器"定位（不搬 mac 画布/看板列）；分支卡补状态分布迷你条与进度。
- 任务详情中的"项目上下文"更名为"空间 / 分支"（术语对齐，现文案为"项目/项目分支"，`ContentView.swift:2332, 3445-3463`）。

**任务详情（TaskDetailView 延续）**
- 维持全屏 sheet 形态替代 mac 右侧 Context Panel；保留 Step 列表与状态快捷操作；hero 区增加空间/分支 chip 替换 module pill（`ContentView.swift:2305`）。

**回收站（升级）**
- 补"彻底删除"（带确认）与"清空回收站"；引入与 mac 一致的 15 天保留期文案与自动清理（`PlannerStore.swift:23`）。

**我的/数据页（新建 DataScreen）**
- 统计卡（总数/已完成/完成率/逾期）+ 状态分布条 + 空间进度 + 周期汇报复制（迁移并重写 `SummaryScreen` 逻辑，剔除 module 维度）。

### 3.3 术语与色彩收敛

- 全局替换：模块 → 空间/分支；项目 → 空间；项目分支 → 分支。涉及 `ContentView.swift:3406, 3445-3475, 2332-2344`、`SpaceScreen.swift:24-27`（"新建项目"）、`NotificationScheduler.swift:114` 等。
- 状态四色收敛为单一 `SeqraIOSPalette` 语义函数，删除 `AddToDailyBoardSheet.StatusPillColor`；"推进中"色值与 mac warning #F5A623 对齐。

---

## 4. 分期开发计划

### P0 —— 数据模型迁移 + 核心页面（地基，不可并行绕过）

目标：删旧 module、补 cycleID（如协议冻结需要）、统一写入验证、今日页与任务页达标。

1. **数据层**
   - `Models/TaskModels.swift`：删除 `module` 字段（含 `TaskConflictSnapshot`、`SeedData`）；视协议结论决定是否新增 `cycleID`。SwiftData 轻量迁移 + `StorageMigrationSafety.swift` 目标版本号升 4。
   - 同步 DTO 同步剔除/新增字段：`Network/SyncService.swift:7-29, 616-651`；旧 `ServerModuleDTO`/`SharedModuleStore`（`Network/SharedModuleStore.swift`）下线。
   - **写入完整性验证**（决策 7）：所有 `try? context.save()` 改为显式 do-catch + 失败上报（`SyncService.swift:436, 458, 510`、`ContentView.swift:4470-4627` 等）；拉取全量重建增加"条数 + 关键字段抽验"读回校验（`SyncService.swift:441-463`）；JSON 队列写失败升级为可见错误（`DailyPlacementStore.swift:42-55`）。
   - 旧数据迁移策略：存量 `module` 值如何处理（丢弃 or 映射进默认空间分支）需产品确认（开放问题）。
2. **今日页**：`TodayScreen.swift` hero 大卡 + 今日任务去重；`AddToDailyBoardSheet.swift:175-183` 色映射删除，改用全局 `statusColor`。
3. **任务页**：`ContentView.swift` 中 `TodoScreen` 改状态分组；`TaskCard`（`ContentView.swift:2103-2190`）元信息 module → 空间/分支；`TaskEditorView`（`ContentView.swift:3385-3711`）删除模块行、保留空间/分支归属，术语替换。
4. **回收站**：`RecycleBinScreen`（`ContentView.swift:1392-1431`）补彻底删除/清空 + 15 天保留逻辑（新增 store 层清理任务）。
5. **色彩单点**：`SeqraIOSTheme.swift` 增加语义 token，全局替换 `ContentView.swift:4182-4197` 调用点。

P0 涉及文件：`Models/TaskModels.swift`、`Models/SpaceModels.swift`、`StorageMigrationSafety.swift`、`SeqraApp.swift`（迁移注册）、`Network/SyncService.swift`、`Network/SharedModuleStore.swift`（删除）、`TodayScreen.swift`、`AddToDailyBoardSheet.swift`、`ContentView.swift`（TaskCard/TodoScreen/TaskEditorView/RecycleBinScreen/色彩函数）、`SeqraIOSTheme.swift`。

### P1 —— 周期甘特 + 数据页 + 空间页增强

1. 新建 `CycleScreen.swift`：周甘特 + 月/季降级视图 + 筛选；抽取共享 `CycleDerivation`（可由 `ContentView.swift:3788-3816` 与 mac `CycleDerivation.swift` 双向对齐）。
2. 新建 `DataScreen.swift`：统计卡 + 状态分布 + 空间进度 + 周期汇报（重写 `SummaryScreen.swift` 逻辑后**删除该文件**）。
3. `SpaceScreen.swift`：分支卡补状态分布、术语替换。
4. Tab 结构调整：`ContentView.swift:3715-3741` `AppTab` 重排（今日/周期/任务/空间/我的），`BoardScreen` 去留随周期页定型。

### P2 —— 同步协议 v3 与体验收尾

1. 与 mac/服务器冻结协议 v3：module 字段下线、cycle_id 去留、今日重点上限语义；`syncProtocolVersion` 升级与旧服务器兼容策略（`SyncService.swift:386`、`ServerConnectionService.swift:6`）。
2. 今日重点上限对齐（取消 or 全端统一 3 个）。
3. 15 天自动清理、通知文案去 module（`NotificationScheduler.swift:114`）、冲突 diff 剔除 module 行（`ContentView.swift:4162`）。
4. 周期页月/季完整甘特（横向滚动）、iPad 横屏适配。

---

## 5. 风险与开放问题

1. **同步协议走向（最大开放问题）**：Node 服务器 schema 仍保留 `module`（`server/src/schema.js:65`），mac 原生库已删除。协议 v3 由谁冻结、服务器 schema 是否随 mac v4 收敛、iOS 老版本（1.5.1 在网设备）与新服务器的兼容窗口——均需 mac 端维护者决策后再动 iOS 数据层，否则 P0 的 DTO 改动会反复。
2. **旧数据迁移**：iOS 存量任务的 `module` 值（含 SeedData 五分类）是丢弃还是映射为某空间分支，未决策；迁移失败回滚依赖 `StorageMigrationSafety` 快照机制（目前仅文件级备份，未验证恢复路径——**待确认**）。
3. **今日重点上限**：iOS 3 个 vs mac 无上限，语义冲突，需产品裁决。
4. **cycleID 是否上协议**：mac 已持久化 `tasks.cycle_id` 但周期语义为派生（`CycleDerivation.swift:4-6` 注释明确"不再依赖 cycles 表记录"）；iOS 是否需要该字段取决于 mac 端 cycle_id 的真实用途，**未验证/待确认**。
5. **旁路存储技术债**：placements/队列存 JSON + UserDefaults 是过渡方案（`DailyBoardModels.swift:7-9` 自述），2.0 应借迁移窗口收编进 SwiftData，否则写入验证（决策 7）无法闭环。
6. **拉取全量重建的破坏性**：`replaceLocalTasksFromDesktop` 先删后插（`SyncService.swift:441-463`），在引入 cycleID/新字段迁移期间风险放大，建议 P0 改为增量 merge 或加事务性保护。
7. **死代码清理**：`SummaryScreen.swift`（439 行）当前无入口，P1 迁移其汇报能力后应删除，避免继续维护双份逻辑。

---

*报告完。审计过程未修改任何被审计代码；所有行号基于 2026-07-18 工作区快照。*
