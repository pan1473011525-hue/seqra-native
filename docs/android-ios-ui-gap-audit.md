# Android -> iOS UI Gap Audit

> 日期：2026-07-11  
> 阶段：Android -> iOS UI Alignment Audit + Refactor / Phase 1  
> 范围：只审查，不修改 Android / iOS / Server / Sync 协议 / 数据库  
> UI 真源：`ios/Seqra-iOS/` 当前 SwiftUI 实现  

## 结论摘要

Android Phase 1 的主要问题不是单纯视觉差距，而是已经出现多处产品结构偏移：

- iOS 当前一级入口是 4 个：看板 / 今日 / 待办 / 设置。Android 当前 Bottom Navigation 只有 3 个：看板 / 待办 / 设置。
- iOS 的“今日”是一级 Tab，并且基于 `DailyPlacementStore` 的每日排布；Android 当前把“今日”放在 Dashboard 快捷入口，并用 `dueDate == today` 临时推导。
- iOS 的 Dashboard 是周期看板：周期筛选、排序、搜索、完成状态筛选、周期任务列表。Android 当前 Dashboard 是首页式聚合：今日任务、最近任务、今日/待办/统计快捷卡片。
- iOS 的 Summary 从 Today 页进入，属于“任务总结”；Android 当前 Summary 从 Dashboard 快捷卡片进入，且内容模型更像简单统计页。
- Task Card 的信息顺序、卡片高度、优先级色条、元数据压缩方式、便签呈现与 iOS 不一致。
- Settings 分组大体接近，但 Android 缺少 iOS 的同步冲突、通知设置、关于我们二级页结构；配对入口也从 iOS 扫码主路径偏到了手动 IP/端口。

因此，后续修改需要 Navigation 重构。建议按 P0 -> P1 -> P2 -> P3 顺序执行，先修正一级入口、Today 职责、Dashboard 职责、Summary 入口，再做布局与视觉组件收敛。

## 审查依据

- Android 规范：`docs/android-ui-design-spec.md`
- 既有报告：`docs/android-ios-ui-alignment-report.md`
- 既有视觉报告：`docs/android-ios-visual-review-phase1.md`
- 仓库边界：`docs/repository-architecture.md`
- iOS 真源：`ios/Seqra-iOS/Seqra-iOS/ContentView.swift`
- iOS Today 真源：`ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift`
- iOS Summary 真源：`ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift`
- iOS 添加今日真源：`ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift`
- Android 导航：`android/app/src/main/java/com/seqra/mobile/ui/navigation/SeqraNavHost.kt`
- Android Tab：`android/app/src/main/java/com/seqra/mobile/navigation/SeqraTab.kt`
- Android 页面与组件：`android/app/src/main/java/com/seqra/mobile/ui/**`

## 严重等级

- P0：产品结构错误，例如 Tab 错误、入口错误、页面职责错误。
- P1：布局错误，例如固定区域/滚动区域/页面层级不符合 iOS。
- P2：组件视觉错误，例如卡片、按钮、颜色、密度不一致。
- P3：细节错误，例如文案、图标、微间距、次要状态。

## 全局信息架构差异

### iOS 当前一级入口

iOS `AppTab` 当前为：

- 看板
- 今日
- 待办
- 设置

iOS `ContentView` 中 `selectedTab` 分发到 `BoardScreen`、`TodayScreen`、`TodoScreen`、`SettingsScreen`。底部 `LiquidFlatTabBar` 使用 `AppTab.allCases` 渲染，因此“今日”是明确的一级入口。

### Android 当前一级入口

Android `SeqraTab` 当前为：

- 看板
- 待办
- 设置

`SeqraNavHost` 只把 `dashboard / tasks / settings` 识别为 main tab。`today / summary / sync / recycle-bin / editor` 都是二级 route。

### 审查结论

这是 P0 级信息架构错误。Android 不能继续按 3 Tab 结构推进，因为它会把 iOS 的一级 Today 挤压成 Dashboard 快捷入口，并连带改变 Summary 的入口与页面职责。

## Dashboard

### iOS 当前行为

- 页面入口：底部 Tab「看板」。
- 布局结构：`NavigationStack` 内垂直结构，上方 108pt 固定头部区域，下方任务列表滚动。
- 固定区域：标题「任务看板」、周期副标题、搜索按钮、排序按钮、添加按钮、周期 segmented control。
- 滚动区域：`ScrollView + LazyVStack`，展示「周期任务」。
- 操作入口：搜索弹窗、排序弹窗、新建任务、完成状态筛选、任务卡点击详情、左滑删除。

### Android 当前实现

- 页面入口：底部 Tab「看板」。
- 布局结构：`Scaffold` topBar 内放标题、日期、三个快捷卡片；内容区显示「今日任务」和「最近任务」。
- 固定区域：标题「序格」、当前日期、今日/待办/统计快捷卡片。
- 滚动区域：今日任务列表、最近任务列表。
- 操作入口：新建任务、跳转 Today、跳转 Todo、跳转 Summary、打开任务详情。

### 差异

- P0：页面职责错误。iOS Dashboard 是周期任务看板，Android Dashboard 是首页聚合页。
- P0：Android 自行增加 Today / Todo / Summary 快捷入口，改变了 iOS 的入口结构。
- P0：iOS 有周期筛选 `week / month / quarter / all`，Android Dashboard 没有周期维度。
- P1：iOS Dashboard 任务列表只展示周期任务；Android 同时展示今日任务和最近任务。
- P1：iOS 有搜索、排序、完成状态筛选；Android 仅提供 Dashboard 快捷入口。
- P2：Android 顶部卡片化快捷入口密度与 iOS 工具型头部不一致。

### 差异等级

P0。

## Todo

### iOS 当前行为

- 页面入口：底部 Tab「待办」。
- 布局结构：固定头部 + `ScrollView` 分组列表。
- 固定区域：标题「待办」、说明「按 deadline 自动分组，先处理最紧的任务」、搜索按钮、排序按钮、状态 segmented control。
- 滚动区域：按 deadline 分组后的任务卡列表。
- 操作入口：搜索弹窗、排序弹窗、状态筛选、任务卡点击详情、左滑删除。

### Android 当前实现

- 页面入口：底部 Tab「待办」。
- 布局结构：`Scaffold` topBar 内放标题、搜索框、状态 FilterChip、模块 FilterChip；内容区 `LazyColumn` 分组任务。
- 固定区域：标题、常驻搜索框、状态筛选、模块筛选。
- 滚动区域：分组任务卡列表。
- 操作入口：搜索输入、状态筛选、模块筛选、任务卡详情。

### 差异

- P1：iOS 搜索是右上角按钮触发弹窗；Android 搜索框常驻，占用更多垂直空间。
- P1：iOS Todo 筛选是 `全部 / 规划中 / 推进中`；Android 是 `全部 / 未完成 / 已完成`。
- P1：iOS Todo 没有模块 FilterChip 行；Android 增加模块筛选，改变了顶部控制层级。
- P1：iOS 有排序入口；Android Todo 当前无排序入口。
- P2：Android 顶部控件密度更高但不等价，Chip 行多，任务列表首屏被压缩。
- P3：Android 搜索范围包括备注；iOS 当前搜索标题、模块、负责人。

### 差异等级

P1。

## Today

### iOS 当前行为

- 页面入口：底部 Tab「今日」。
- 布局结构：页面头部 + 日期切换条 + 错误提示区域 + 今日列表/空状态。
- 固定区域：标题「今日任务」、数量、按钮「任务总结」、按钮「添加」、日期左右切换条。
- 滚动区域：`ScrollView + LazyVStack` 的今日任务卡列表。
- 操作入口：任务总结、添加到今日、左右切换日期、点击日期回到今天、任务点击详情、左滑移除。
- 数据职责：使用 `DailyPlacementStore.effectivePlacements(for:)`，不是直接筛 `dueDate == today`。

### Android 当前实现

- 页面入口：Dashboard 快捷卡片进入二级页。
- 布局结构：`Scaffold + SeqraTopBar`，标题「今日任务」，右侧加号。
- 固定区域：TopBar。
- 滚动区域：`dueDate == today` 的任务列表。
- 操作入口：新建任务、任务详情、返回 Dashboard。
- 数据职责：从 activeTasks 过滤 `dueDate == LocalDate.now()`。

### 差异

- P0：入口错误。iOS Today 是一级 Tab；Android Today 是 Dashboard 子页。
- P0：页面职责错误。iOS Today 是每日排布/今日看板；Android Today 是截止日期筛选结果。
- P0：Android 缺少日期切换，因此不能表达 iOS 的任意日期今日看板。
- P0：Android 的加号是新建任务；iOS 的「添加」是从未完成任务中加入今日列表。
- P0：Android 缺少左滑移除今日任务的语义。
- P1：Android 缺少「任务总结」入口，导致 Summary 入口错位。
- P1：Android 空状态文案指向“创建新任务时截止日期设为今天”，与 iOS“从任务看板加入今日任务”冲突。

### 差异等级

P0。

## Summary

### iOS 当前行为

- 页面入口：Today 页顶部「任务总结」按钮进入二级页。
- 布局结构：NavigationStack 二级页，顶部系统导航标题「任务总结」，内容包含周期选择、周期日期切换、统计栏、按状态分组任务列表、底部复制 action bar。
- 固定区域：导航标题；底部 action bar 可折叠。
- 滚动区域：按状态分组的任务列表。
- 操作入口：周期切换、日期周期前后移动、复制总结/复制统计、任务详情。

### Android 当前实现

- 页面入口：Dashboard 快捷卡片「统计」进入二级页。
- 布局结构：`Scaffold + SeqraTopBar("任务统计")`，顶部统计卡片，下面最近完成列表。
- 固定区域：TopBar。
- 滚动区域：统计卡片和最近完成列表一起滚动。
- 操作入口：返回；无周期切换、无复制 action bar。

### 差异

- P0：入口错误。iOS Summary 从 Today 进入，Android 从 Dashboard 进入。
- P0：页面职责不一致。iOS 是周期任务总结与复制输出；Android 是简单统计和最近完成。
- P1：Android 缺少周期 `week / month / quarter / year` 选择与周期前后切换。
- P1：Android 缺少按状态分组任务列表。
- P1：Android 缺少底部复制 action bar。
- P2：Android 统计卡片是卡片网格；iOS 是更紧凑的 stats bar。

### 差异等级

P0。

## Task Detail

### iOS 当前行为

- 页面入口：任务卡点击后以 sheet 形式展示详情。
- 布局结构：`NavigationStack + ScrollView`，顶部导航标题「任务详情」，左侧「关闭」。
- 固定区域：系统 sheet 导航栏。
- 滚动区域：详情 hero、详情指标 grid、快速推进、便签编辑、底部操作按钮。
- 操作入口：关闭、快速推进状态、便签快速更新、应用调整、编辑完整信息。

### Android 当前实现

- 页面入口：任务卡点击后以 `selectedTaskId` 覆盖当前 NavHost 内容，隐藏 bottom bar。
- 布局结构：`Scaffold + SeqraTopBar("任务详情")`，右侧编辑、删除图标；内容滚动。
- 固定区域：TopBar。
- 滚动区域：任务 hero、完整信息列表、快速编辑面板。
- 操作入口：返回、编辑、删除、状态 chip、便签输入、应用调整。

### 差异

- P1：iOS 详情是 sheet，Android 是全屏覆盖式详情；返回路径和页面深度不完全一致。
- P1：iOS 不在详情 TopBar 放删除，删除主要在列表左滑；Android 把删除作为详情顶栏动作，风险更高。
- P1：iOS hero + detail grid 强调开始日期、截止日期、优先级、进度；Android 用纵向 `DetailRow` 列表，层级更平。
- P2：Android hero 缺少 iOS 左侧优先级色条、颜色 wash、阴影/边框组合。
- P2：Android 快速编辑区使用横向 Chip，iOS 是 2 列 action button，更清晰。

### 差异等级

P1。

## Task Editor

### iOS 当前行为

- 页面入口：新建/编辑任务以 sheet 展示。
- 布局结构：`NavigationStack + ScrollView`，系统导航标题「添加任务」或「编辑任务」。
- 固定区域：导航栏取消/保存。
- 滚动区域：三个面板：任务信息、状态、便签。
- 操作入口：取消、保存、模块分类下拉、开始/截止日期、优先级、进度、卡片颜色、便签。

### Android 当前实现

- 页面入口：二级 route `task/new`、`task/{taskId}/edit`。
- 布局结构：`Scaffold + SeqraTopBar`，保存按钮在滚动内容底部。
- 固定区域：TopBar 返回。
- 滚动区域：一组连续 OutlinedTextField、日期 TextButton、优先级/状态/便签颜色 chip、备注、保存按钮。
- 操作入口：返回、保存、文本输入、日期弹窗、chip。

### 差异

- P1：iOS 编辑器是 sheet；Android 是导航二级页。
- P1：iOS 保存/取消固定在导航栏；Android 保存按钮在滚动末尾。
- P1：iOS 信息分成「任务信息 / 状态 / 便签」面板；Android 是连续表单，层级弱。
- P1：iOS 模块是固定选项菜单；Android 模块是自由文本输入，默认值还是「手机端」。
- P2：iOS 卡片颜色为 `sage / sky / lavender / wheat / peach / paper`；Android 是 `paper / red / orange / yellow / green / blue / purple`，视觉语义不一致。
- P2：Android 日期字段 disabled 后另配 TextButton，交互层级比 iOS 分散。

### 差异等级

P1。

## Settings

### iOS 当前行为

- 页面入口：底部 Tab「设置」。
- 布局结构：`NavigationStack + List(.insetGrouped)`。
- 固定区域：底部 Tab；进入设置详情页时隐藏 Tab。
- 滚动区域：设置 List。
- 操作入口：
  - 顶部设备卡：已配对/未配对、server URL、连接状态、同步消息。
  - 任务同步：拉取任务、推送到电脑、配对电脑。
  - 数据：同步冲突、回收站。
  - 通用：外观设置、通知设置、关于我们。
  - 二级页：同步冲突、回收站、通知设置、关于我们。

### Android 当前实现

- 页面入口：底部 Tab「设置」。
- 布局结构：`Column + LazyColumn`，顶部 SnackbarHost。
- 固定区域：无固定导航标题；Snackbar 在 Column 顶部。
- 滚动区域：设置内容。
- 操作入口：
  - PairedComputerCard：手动 IP/端口输入、保存、测试连接。
  - 任务同步：拉取、推送、配对电脑。
  - 数据：同步状态、回收站。
  - 通用：外观设置、关于。
  - 配对 Dialog：手动输入 IP/端口，明确写着扫码配对尚未实装。

### 差异

- P0：配对主路径不一致。iOS 通过 QRScanner 扫码配对；Android 设置页主路径是手动 IP/端口，并提示扫码尚未实装。
- P1：iOS 数据分组入口是「同步冲突」与「回收站」；Android 是「同步状态」与「回收站」，缺少冲突页入口。
- P1：iOS 通用分组有「通知设置」和「关于我们」二级页；Android 只有外观占位和只读关于行。
- P1：iOS 设置使用 insetGrouped List + section card；Android 使用普通 LazyColumn + 自定义 panel，结构相似但层级和系统感弱。
- P2：Android PairedComputerCard 暴露 IP 输入框、保存、测试连接，占用大量设置首屏；iOS 顶部设备卡更偏状态概览，配对动作在任务同步分组。
- P3：文案不一致：「关于」 vs 「关于我们」，「未配对电脑」 vs 「尚未配对」。

### 差异等级

P0。

## Sync

### iOS 当前行为

iOS 没有独立的「同步状态」页面。同步相关能力在 Settings 内分散表达：

- 顶部设备卡显示配对状态、server URL、连接状态、同步消息。
- 任务同步分组提供拉取、推送、配对电脑。
- 数据分组提供同步冲突二级页。
- 拉取/推送直接在 Settings 操作，冲突处理进入二级页。

### Android 当前实现

- 页面入口：Settings -> 数据 -> 同步状态。
- 布局结构：`Scaffold + SeqraTopBar("同步")`。
- 固定区域：TopBar。
- 滚动区域：连接状态 panel、同步信息 panel、拉取/推送按钮、错误文本。
- 操作入口：拉取、推送、返回。

### 差异

- P0：页面存在性/入口错误。Android 独立 Sync 页面在 iOS 当前产品中没有对应一级或二级页面；iOS 对应的是 Settings 内状态 + 同步冲突页。
- P1：Android 把拉取/推送重复放在 Settings 和 Sync 两处，增加入口重复。
- P1：Android Sync 页面没有 iOS 的同步冲突处理职责。
- P2：如果保留该页作为 Android 平台适配页，需要降级为 Settings 内部信息层，而不能作为与 iOS 等价页面。

### 差异等级

P0。

## Task Card 组件审查

### iOS 当前行为

- 固定高度：board 132pt，todo 124pt。
- 结构顺序：左侧优先级色条；标题 + 状态胶囊；元数据一行 `module / owner / dueDate`；便签文本。
- 视觉：16pt 圆角，半透明卡片渐变，note color wash，accent stroke，轻阴影。
- 密度：标题最多 2 行；todo 便签 1 行，board 便签 2 行。

### Android 当前实现

- 高度：自适应，不固定。
- 结构顺序：标题 + 状态胶囊；`module · priority`；owner + dueDate 图标行；备注独立浅黄色块。
- 视觉：20dp 圆角，白色实体 surface，1dp outline，无阴影，统一 noteTint。
- 密度：备注最多 2 行，所有密度一致。

### 差异等级

- P1：信息顺序不一致，Android 把 priority 放到元数据文本，iOS 用左侧色条表达优先级。
- P2：卡片密度不一致，Android 自适应高度会导致列表节奏不稳定。
- P2：备注呈现不一致，Android 使用统一黄色备注块；iOS 使用任务 noteColor wash 直接影响卡片底色。
- P2：Android 缺少 board/todo density 分支。
- P3：Android 元数据日期格式与 iOS compact formatter 不一致。

## 颜色、字体、间距审查

### 颜色系统

- iOS 当前主交互色偏系统蓝，浅色下 `SeqraIOSPalette.blue/accentBright` 接近 `#3B82F6`，底部 Tab 选中也为蓝色渐变。
- Android 规范与实现主色为灰绿 `#167A72`。
- 这不是单纯 token 取值差异：Android 规范已与 iOS 当前实装发生冲突。按本次规则应以 iOS 实际实现为准。

差异等级：P2。

### 字体层级

- iOS 头部多使用 `title2.bold`、正文/说明多为 caption/subheadline，工具型密度较高。
- Android 使用 Material typography，Dashboard 用 `headlineMedium`，Settings/Todo 用 `titleLarge`，部分页面标题尺度偏大且不统一。

差异等级：P2。

### 间距与卡片密度

- iOS 主要水平 padding 20，任务列表间距 10-14，固定头部高度 108。
- Android 多数页面水平 padding 16，卡片内容 padding 16，列表 spacing 12-16，但由于搜索框/模块 Chip 常驻，Todo 首屏任务密度低于 iOS。

差异等级：P2。

## P0 问题列表

1. Bottom Navigation 数量错误：Android 3 个一级入口，iOS 4 个一级入口。
2. Today 入口错误：Android Today 是 Dashboard 子页，iOS Today 是一级 Tab。
3. Today 页面职责错误：Android 用截止日期筛选，iOS 用 daily placements。
4. Today 添加语义错误：Android 新建任务，iOS 添加已有未完成任务到今日。
5. Dashboard 页面职责错误：Android 聚合今日/最近/统计，iOS 是周期任务看板。
6. Dashboard 自行增加快捷入口：Today/Todo/Summary 快捷卡片改变 iOS 信息架构。
7. Summary 入口错误：Android 从 Dashboard 进入，iOS 从 Today 进入。
8. Summary 页面职责错误：Android 简单统计，iOS 是周期总结与复制输出。
9. Settings 配对主路径错误：Android 手动 IP/端口为主，iOS 扫码配对为主。
10. Sync 页面存在性/入口错误：Android 独立 Sync 页面没有 iOS 当前对应页面。

P0 总数：10。

## 预计修改范围

后续如果确认修改，预计需要改动以下 Android 范围：

- `android/app/src/main/java/com/seqra/mobile/navigation/SeqraTab.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/navigation/SeqraNavHost.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/dashboard/DashboardScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/today/TodayScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/summary/SummaryScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/todo/TodoScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/settings/SettingsScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/detail/TaskDetailScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/editor/TaskEditorScreen.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/components/SeqraTaskCard.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/theme/SeqraTheme.kt`

可能需要新增 Android UI 层状态/模型以表达 daily placements，但不得修改 Server、Sync 协议、iOS 代码或数据库。若当前 Android 数据层尚无 daily placement cache，只能先做 UI 结构预留和空态/入口对齐，待协议/数据层另行确认。

## 是否需要 Navigation 重构

需要。

最低必要重构：

1. Bottom Navigation 改为 4 Tab：看板 / 今日 / 待办 / 设置。
2. Today 改为 main tab route，不再从 Dashboard 快捷入口进入。
3. Dashboard 删除 Today / Todo / Summary 快捷卡片，回到周期看板职责。
4. Summary 改为 Today 的二级入口。
5. Sync 独立页面不再作为 iOS 对等页面；优先把同步状态留在 Settings 内，冲突处理按 iOS 的「同步冲突」二级页建模。

## 停止点

本报告只完成审查。未修改 Android 代码、iOS 代码、Server、Sync 协议或数据库。
