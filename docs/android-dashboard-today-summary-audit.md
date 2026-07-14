# Android Dashboard / Today / Summary Product Behavior Audit

Phase: Android Phase 1.8.4

Scope: audit only. No Android, iOS, Server, database, task schema, or sync protocol changes were made.

Source of truth:

- iOS current implementation under `ios/Seqra-iOS/Seqra-iOS/`
- Mac/Server data shape only where iOS behavior depends on synced data, especially `daily_task_placements`

Priority definitions:

- P0: product logic error
- P1: page structure / interaction structure error
- P2: UI difference

## Dashboard

### iOS行为

- 页面职责：一级 Tab `看板`，显示周期任务看板，不承担 Today/Todo/Summary 聚合入口。
- 数据来源：`ContentView.boardTasks` from `activeTasks`。
  - `activeTasks` 合并 SwiftData 本地任务、pulled visible tasks、pending delete queue，并排除 deleted/pending-deleted 任务。
  - `boardTasks` 先按当前 `BoardPeriod` 与 `selectedDate` 过滤，再按搜索过滤，最后用全局 `sortMode` 排序。
- 周期规则：`BoardPeriod = week / month / quarter / all`。
  - week 以周一到周日为边界。
  - month 是自然月。
  - quarter 是自然季度。
  - all 是 1900-01-01 到 2100-12-31 的全览范围。
  - 任务入选规则是任务 `[startDate, max(dueDate, startDate)]` 与周期范围相交。
- 已完成任务显示规则：Board 内部有 `BoardCompletionFilter = unfinished / done`。
  - 默认 `unfinished`，只显示 `status != .done`。
  - 可切换到 `done`，只显示 `status == .done`。
- 排序规则：顶部排序入口是 `CompactOptionPopover`。
  - 选项：`按截止日期 / 按优先级 / 按进度`。
  - 截止日期排序：dueDate -> sortOrder -> title -> id。
  - 优先级排序：高 > 中 > 低，再走截止日期稳定排序。
  - 状态排序：待开始 -> 规划中 -> 推进中 -> 已完成，再走截止日期稳定排序。
- 筛选规则：
  - 周期筛选使用 segmented control。
  - 完成状态筛选使用 popover。
  - 搜索入口是右上角搜索按钮，搜索 title/module/owner/note。
- 新建入口：右上角 `+`，打开任务编辑器。
- 列表操作：任务卡片可点开详情；支持 swipe delete。

### Android当前

- 实际路由使用 `android/.../ui/dashboard/DashboardScreen.kt`。
- 数据来源：`SeqraNavHost` 传入 `state.activeTasks`，即 `deletedAt == null` 的任务列表。
- 周期规则：`BoardPeriod = Week / Month / Quarter / All`，任务 `[startDate, dueDate]` 与周期范围相交。
- 已完成任务显示规则：`BoardCompletionFilter = Unfinished / Done`，默认 `Unfinished`。
- 排序规则：`BoardSortMode = Deadline / Priority / Status`，但点击排序按钮直接轮换模式。
- 筛选规则：
  - 周期用 chips。
  - 完成状态筛选是一个 chip，点击直接轮换。
  - 搜索弹窗只搜 title/module/owner，不搜 note。
- 新建入口：右上角 `+` 正常进入 TaskEditor。
- 列表操作：任务卡片可点开详情；无 swipe delete。
- 备注：`android/.../ui/board/BoardScreen.kt` 仍存在旧壳子，但当前 NavHost 主路径未使用。

### 差异

| 差异 | 优先级 | 说明 |
|---|---|---|
| 排序入口不是 popover/menu，而是点击直接轮换 | P1 | 与 iOS `CompactOptionPopover` 不一致，用户无法直接看到/选择排序模式。 |
| 完成状态筛选不是 popover，而是 chip 点击轮换 | P1 | iOS 有明确 `未完成/已完成` 选择菜单；Android 需要用户反复点击猜测状态。 |
| 搜索未覆盖 note | P1 | iOS `taskMatchesSearch` 搜索 title/module/owner/note；Android 少了 note。 |
| 周起始使用 `WeekFields.of(Locale.getDefault())` | P0 | iOS 固定周一作为周起始；Android 受系统 Locale 影响，可能导致周期数据范围不一致。 |
| 排序稳定 fallback 不含 sortOrder/id | P1 | iOS 排序稳定规则是 dueDate -> sortOrder -> title -> id；Android 目前是 dueDate/title 或 status/priority 后 dueDate。 |
| 列表不支持 swipe delete | P1 | iOS Board 卡片支持 swipe delete；Android 只能从详情底部删除。 |
| 视觉控件形态与 iOS capsule/popover 不一致 | P2 | 属视觉和组件体验差异，低于业务逻辑。 |

## Today

### iOS行为

- 页面职责：一级 Tab `今日`，显示某一天的 Daily Placement 列表，不等同于 dueDate=today。
- 今日任务来源：
  - `TodayScreen.loadItems()` 读取 `DailyPlacementStore.shared.effectivePlacements(for: dateString)`。
  - placement 的 `taskId` 与传入的 `activeTasks` 匹配后生成 `DailyTaskItem`。
  - `DailyPlacementStore` 持久化 `seqra_daily_placements.json`。
  - 同步拉取时，`SyncService` 从 server `daily_task_placements` payload 解析并 `replaceAll`。
- 日期切换：
  - `selectedDate` 默认今天。
  - 左右按钮切换前一天/后一天。
  - 点击日期回到今天。
- 添加方式：
  - 顶部 `添加` 打开 `AddToDailyBoardSheet`。
  - 可添加任务来源是 `tasks.filter { deletedAt == nil && status != .done && !alreadyAdded }`。
  - 支持搜索 title/module/owner。
  - 添加写入 `PendingDailyPlacementMutation(type: .add)`，placementId 是本地 `local-*`。
- 排序：
  - `DailyPlacementStore.placements(for:)` 按 `sortOrder` 升序。
  - `effectivePlacements` 合并 pending add/remove/reorder 后保持/返回 sortOrder 顺序。
- 移除逻辑：
  - 列表 swipe action 是 `移除`。
  - 如果 placement 是本地 `local-*` 且未同步，删除对应 pending add mutation。
  - 如果是 server placement，写入 pending remove mutation。
- 完成状态：
  - 添加 Sheet 排除 done 任务。
  - 已经在今日列表里的任务如果后来完成，Today 仍按 placement 显示，只要 task 仍在 activeTasks 中且未删除。
- Summary 入口：顶部 `任务总结` 进入 `SummaryScreen(tasks: tasks, ...)`。
- 详情入口：Today 卡片点击打开详情。

### Android当前

- 页面职责：一级 Tab `今日`，但当前是结构占位。
- 今日任务来源：
  - `TodayScreen.kt` 内 `val todayItems = emptyList<SeqraTask>()`。
  - 不读取 server `daily_task_placements`。
  - Android `SeqraApiClient.fetchTasks()` 当前只解析 `tasks` 和 `modules`，没有解析 `daily_task_placements`。
- 日期切换：有 selectedDate 和左右按钮；点击日期回到今天。
- 添加方式：顶部 `添加` 是 `TextButton(onClick = {})`，无行为。
- 排序：无 DailyPlacement 数据，因此无 sortOrder 排序。
- 移除逻辑：无今日列表数据和移除操作。
- 完成状态：因列表永远为空，无法体现 iOS 的 placement 规则。
- Summary 入口：顶部 `任务总结` 可导航到 Android Summary。
- 详情入口：参数存在 `onOpenTask`，但没有今日列表项调用它。

### 差异

| 差异 | 优先级 | 说明 |
|---|---|---|
| Android Today 不接入 DailyPlacement 数据 | P0 | iOS Today 的核心产品定义是 DailyPlacement，不是空占位，也不是 dueDate 过滤。Android 当前永远空列表。 |
| Android 拉取忽略 `daily_task_placements` payload | P0 | Server 已返回 daily placements；Android 数据层没有模型、解析、存储或 UI 消费。 |
| 添加按钮无行为 | P0 | iOS 可打开 AddToDailyBoardSheet 并写 pending add mutation；Android 点击无效。 |
| 移除逻辑缺失 | P0 | iOS 支持本地 add 撤销和 server placement pending remove；Android 无法移除今日任务。 |
| sortOrder 排序缺失 | P0 | iOS Today 列表顺序由 placement sortOrder 决定；Android 无数据链路。 |
| 完成状态行为无法表达 | P0 | iOS 添加排除 done，但已放入 Today 的任务可继续显示；Android 无法验证/实现该规则。 |
| 空状态多一行“今日排布数据接入后将在这里显示” | P2 | 这是 Android 占位文案；未来接入后应移除。 |

## Summary

### iOS行为

- 页面入口：从 Today 顶部 `任务总结` 进入 `SummaryScreen`，隐藏 tab bar。
- 数据来源：
  - Today 传入 `tasks`，即当前 `activeTasks`。
  - `SummaryScreen.filteredTasks` 再过滤 `task.deletedAt == nil` 且任务日期范围与当前周期相交。
- 周期逻辑：
  - `SummaryPeriod = week / month / quarter / year`。
  - week 使用周一 00:00 到下周一 00:00 的半开区间。
  - month/quarter/year 都是自然周期半开区间。
  - 任务入选规则：`task.startDate < end && task.dueDate >= start`。
  - 支持左右切换周期。
- 展示内容：
  - 顶部周期 segmented control。
  - 周期标题。
  - StatsBar：总计、已完成、推进中、规划中、待开始、完成率。
  - 任务列表按状态分组，顺序：已完成、推进中、规划中、待开始。
  - 每个状态 section 显示数量。
  - 任务卡片可点击打开详情。
- 操作入口：
  - 底部 action bar：复制汇报文本、复制表格。
  - 支持滑动折叠/展开 action bar。
  - 复制会写入 `UIPasteboard` 并显示 toast。
  - Report/Text 输出包含周期标题、统计、分状态任务、模块、负责人、截止、便签。
  - Table 输出 tab-separated：名称、模块、负责人、状态、开始、截止、便签。

### Android当前

- 页面入口：`SeqraNavHost` 中 Summary 从 Today 的 `onSummary` 进入；没有独立主入口。
- 数据来源：
  - `SummaryScreen(tasks = state.tasks)`，页面内部过滤 `deletedAt == null`。
  - 任务日期范围通过 `SeqraTask.overlaps(bounds)` 与当前周期相交。
- 周期逻辑：
  - `SummaryPeriod = Week / Month / Quarter / Year`。
  - Week 使用 `WeekFields.of(Locale.getDefault())` 计算周起始。
  - 支持左右切换周期。
- 展示内容：
  - 周/月/季度/年 chips。
  - 周期标题。
  - 统计项：总计、已完成、推进中、规划中、待开始、完成率。
  - 任务列表按状态分组，顺序：DONE、IN_PROGRESS、PLANNING、TODO。
  - 每个状态 section 显示数量。
  - 行内容是 `SeqraPanel` 文本，不是可点击 TaskCard。
- 操作入口：
  - 底部有“复制汇报文本”“复制表格”两个按钮。
  - 两个按钮 `onClick = {}`，当前无复制行为、无 toast、无折叠行为。

### 差异

| 差异 | 优先级 | 说明 |
|---|---|---|
| 复制汇报文本/复制表格按钮无行为 | P0 | iOS 复制到剪贴板并显示反馈；Android 当前操作入口是空实现。 |
| Summary 任务行不可点击打开详情 | P0 | iOS 任务卡片可打开详情；Android `SeqraPanel` 行无点击行为。 |
| Week 周期使用 Locale 默认周起始 | P0 | iOS 固定周一到周日/下周一；Android 可能随系统 Locale 变化导致统计周期不同。 |
| Android Summary 使用简化行，不复用 TaskCard | P1 | iOS 使用 TaskCard density `.todo`，信息密度和可操作性更强。 |
| 底部 action bar 没有折叠/展开行为 | P1 | iOS 滚动拖拽可折叠 action bar；Android 固定 bottomBar。 |
| 复制内容生成逻辑缺失 | P0 | 不只是按钮无反馈，Android 也没有 report/table 文本构造规则。 |
| 周期 label 细节略不同 | P2 | Android label 基本可用，但视觉/格式仍未完全贴近 iOS。 |

## Cross-page Findings

| 发现 | 优先级 | 说明 |
|---|---|---|
| DailyPlacement 是剩余最大产品逻辑缺口 | P0 | Today 的数据来源、添加、移除、排序、完成状态都依赖 DailyPlacement；Android 当前没有该链路。 |
| Week boundary 应统一为 iOS/Mac 的周一开始 | P0 | Dashboard 和 Summary 都存在 Locale 默认周起始风险。 |
| Popover/Menu 行为仍不一致 | P1 | Todo 已修复排序菜单；Dashboard 的排序与完成筛选仍是轮换式交互。 |
| Copy/Clipboard 行为缺失 | P0 | Summary 的核心输出能力未实现。 |
| Task row open-detail 行为不完整 | P0 | Summary 缺少任务详情入口；Today 因无列表也缺失。 |

## Suggested Fix Order

1. P0 Today DailyPlacement data chain:
   - Android parse `daily_task_placements` from existing server response.
   - Add Android local placement state/cache if needed without changing schema/protocol.
   - Today list reads effective placements for selected date.
   - Add/remove operations mirror iOS pending mutation behavior, or explicitly stage for Phase 2 if sync mutation is not in Android scope.
2. P0 Week boundary:
   - Replace locale-dependent week calculation with Monday-start logic in Dashboard and Summary.
3. P0 Summary actions:
   - Implement report/table text generation and Android clipboard copy feedback.
   - Make Summary task rows open detail.
4. P1 Dashboard interaction:
   - Convert sort and completion filter from direct cycling to menu/popover selection.
   - Add note search parity.
   - Consider swipe delete parity or an accepted Android-native equivalent.
5. P2 visual refinements:
   - Align chip/popover/action bar visual treatment after P0/P1 behavior is fixed.
