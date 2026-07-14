# Android UI Fidelity Review Phase 2

基线：`71303448 style(android): align visual system with ios`

范围：SeqraTheme、TaskCard、BottomNavigation、Settings、Dashboard、Todo、Today、Summary。

方法：按 impeccable product UI 审查口径，以 iOS 当前 SwiftUI 实现为视觉真源，对照 Android Compose 当前实现。此轮只审查视觉与组件一致性，不修改业务逻辑、数据模型、同步协议或 Server。

优先级：

- P0 产品感知差异：用户第一眼会感到这不是同一套产品界面，或操作表面明显改变页面气质。
- P1 明显视觉差异：结构正确，但控件、密度、固定区域、空状态或组件语言明显不同。
- P2 微调：像素、字体、图标、阴影、边距等细节差异。

## 全局 Shell

### iOS行为/视觉

- 主 Tab 使用 `LiquidFlatTabBar`：右侧对齐的浮动胶囊栏，圆角 29，内边距 5，单项高 46，选中项圆角 23，图标 18、文字 10 semibold。
- TabBar 支持滚动后折叠为 54x54 圆形按钮。
- 主页面顶部多为自定义固定区域，而不是系统默认 TopAppBar。
- 背景为 `SeqraIOSPalette.appBackground` 渐变，表面多为半透明/叠层背景。

### Android当前

- Bottom Navigation 已实现 4 Tab、圆角 29、内边距 5、单项高 46、图标 18、文字 10。
- Bottom bar 使用 `Surface(fillMaxWidth + horizontal 18)`，视觉上接近全宽底栏。
- 没有折叠态。
- Summary/Detail/Editor 等仍使用 `SeqraTopBar`，底层是 Material `TopAppBar`。
- 主题背景是 Material `ColorScheme.background` 单色。

### 差异

- P0：Bottom Navigation 的产品感知仍偏 Android 全宽底栏；iOS 是可折叠、右侧浮动的 liquid bar。虽然入口一致，但 shell 气质仍不是同一产品。
- P1：主页面固定头部高度不统一。iOS Dashboard/Todo 顶部固定区约 108；Android 使用内容自适应 topBar，滚动起点和首屏密度容易漂移。
- P1：Summary/Detail/Editor 的 Material TopAppBar 残留明显，和 iOS inline navigation/custom header 不一致。
- P2：Android 全局背景缺少 iOS 渐变和表面叠层，静态截图会更平、更像 Material app。

## TaskCard

### iOS行为/视觉

- Board 高 132，Todo 高 124。
- 外层 padding 16，卡片圆角 16。
- 左侧 priority 色条宽 5，圆角 4。
- 内容纵向间距：Board 12，Todo 9。
- 标题为 headline semibold，最多 2 行。
- StatusPill：7 点状态圆、caption2 bold、水平 9、垂直 6，背景为状态色 0.11。
- Metadata 顺序固定：module / owner / dueDate，图标依次为 `folder.fill`、`person`、`calendar`，caption medium。
- 卡片背景为 iOS cardBackground + note wash 0.50 + accent stroke 0.32 + shadow radius 10 y 5。

### Android当前

- 高度、padding、色条宽度、圆角、内容间距、StatusPill 尺寸、metadata 顺序已基本对齐。
- 使用 Material `Card`，containerColor 直接取 `ColorPreset.background`。
- elevation 为 Material card elevation 2dp。
- metadata 使用 Material Icons：Folder、Person、CalendarToday。

### 差异

- P1：卡片背景合成方式不同。Android 是整卡实色 note preset 背景；iOS 是白色/玻璃 cardBackground 上叠 note wash。Android 卡片颜色更重，便签色会更抢任务标题和日期。
- P1：Material `Card` elevation 仍有默认 Material 质感；iOS 阴影是自定义黑色透明 shadow，边界更轻。
- P2：metadata 图标为 Material Icon，线条和填充节奏与 SF Symbols 不一致。
- P2：Android metadata icon 未固定到 iOS 12pt 视觉盒，长模块名场景下图标与文字的水平压缩可能不同。
- P2：Android title 使用 `titleMedium 17sp semibold`，接近 iOS headline，但行高由 Material Typography 决定，垂直密度仍需截图测量。

## Dashboard

### iOS行为/视觉

- 顶部固定区域：标题/副标题 + 搜索 + 排序 popover + 新建按钮 + 周期 picker，总高度约 108。
- 搜索、新建、排序使用自定义 `CircleIconButton` 和 `CompactOptionPopover`。
- “周期任务” section title 是 caption semibold secondary，右侧 completion filter 是小胶囊。
- 列表卡片横向 padding 20，section header 横向 padding 24。
- 空状态为 `EmptyPanel`，带 SF Symbol。

### Android当前

- 顶部由 Column 自适应内容高度，没有固定 108。
- 搜索/排序/新增为 Material `IconButton`。
- 周期和完成状态筛选为 Material `FilterChip`。
- 排序按钮当前仍是点击直接切换，不是 popover/menu。
- “周期任务” 使用 `titleMedium`，比 iOS caption section title 更重。
- 空状态为标题 + 副标题文本，无图标面板。

### 差异

- P1：Header fixed area 不一致，首屏滚动区域起点和视觉密度与 iOS 不稳定对齐。
- P1：Material `FilterChip`/`IconButton` 残留，使 Dashboard 工具栏明显 Android 化。
- P1：Dashboard section title 字体层级过高，iOS 是轻量分组标签，Android 更像内容标题。
- P1：空状态缺少 iOS icon panel 语义。
- P2：排序入口交互外观应从直接切换按钮改为 iOS popover 样式；此处属于视觉/控件一致性，不涉及业务规则。

## Todo

### iOS行为/视觉

- 顶部固定区域约 108：标题/副标题 + 搜索 + 排序 popover + filter segmented control。
- Deadline 分组 header 使用 `DeadlineHeader`，横向 padding 24，列表 spacing 14。
- TaskCard 使用 Todo density。
- 搜索为 alert text field，但入口按钮是自定义圆形图标。
- 空状态按同类屏幕应有图标/标题/辅助文案。

### Android当前

- 顶部区域自适应高度。
- 搜索/排序为 Material `IconButton`。
- 排序已为 `DropdownMenu`，但视觉是 Material Menu。
- 筛选为 Material `FilterChip` row。
- 分组 header 使用 `titleMedium` + count bodyMedium。
- 空状态为单行 “没有匹配的任务”。

### 差异

- P1：Filter segmented control 仍是 Material chips，和 iOS 分段胶囊控件差异明显。
- P1：排序菜单是 Material `DropdownMenu`，不是 iOS compact popover 视觉。
- P1：分组 header 字体过大，count 和标题关系不如 iOS 轻。
- P1：空状态缺少图标、标题/副标题层级。
- P2：Header 高度与 Dashboard 一样需要固定化，否则 Todo 与 Dashboard shell 不一致。

## Today

### iOS行为/视觉

- Header：标题 + 数量 + “任务总结”/“添加”两个小胶囊按钮，水平 14、垂直 7，caption bold。
- Date bar：圆角 14 controlSurface 容器，左右 chevron 图标按钮 44x44，中间日期 headline semibold。
- 任务列表 spacing 10，TaskCard 横向 padding 20。
- 移除使用 `SwipeActionRow`，正常列表中不显示“移除”按钮。
- 空状态有 `calendar.badge.clock` 图标 40 light、headline 标题、subheadline 说明。

### Android当前

- Header 使用 Material `TextButton` 作为“任务总结/添加”。
- Date area 是普通 Row + `TextButton` + 文本 `<` `>`。
- 任务列表中每张卡下方额外显示 “从今日移除” TextButton。
- Add sheet 使用 Material `ModalBottomSheet`、`OutlinedTextField`、`ListItem`、`TextButton`。
- 空状态只有文字层级，没有图标。

### 差异

- P0：每张 Today 卡片下方显式 “从今日移除” 按钮改变了 Today 看板密度和操作表面。iOS 是滑动操作，默认态只显示任务卡。
- P1：Header action buttons 仍是 Material TextButton，未对齐 iOS 小胶囊按钮。
- P1：Date bar 缺少 controlSurface 胶囊容器和 SF chevron 图标节奏。
- P1：空状态缺少 iOS 图标，空页面产品感知偏简陋。
- P1：AddToDailyBoard sheet Material 残留明显，包括默认 TextField/ListItem/Button。

## Summary

### iOS行为/视觉

- 页面标题为 inline navigation title。
- Period picker 是 capsule segmented control，选中项为蓝色 capsule，高 32。
- Period navigation 使用 SF chevron 图标。
- Stats bar 是一行 6 个 `StatItem`，value headline bold，label caption2 tertiary。
- Status section title 是 subheadline semibold，count 是 caption medium tertiary。
- 底部复制 action bar 复用 LiquidFlatTabBar 视觉，按钮包含 SF Symbol label，并支持折叠。
- 空状态有 `chart.bar.doc.horizontal` 图标 40 light。

### Android当前

- 顶部使用 `SeqraTopBar` / Material TopAppBar。
- Period selector 为 Material `FilterChip` row。
- Period navigation 为 `TextButton` + `<` `>` 文本。
- Stats 分成两行三列。
- Section title 使用 `titleMedium`，count 使用 secondary text。
- Bottom action bar 接近 iOS 圆角/高度，但内部是 TextButton，无图标，无折叠态。
- 空状态无图标。

### 差异

- P1：Period segmented control 视觉未对齐，FilterChip 是明显 Material 残留。
- P1：Summary 顶部 TopAppBar 与 iOS inline nav 不一致。
- P1：Stats 布局由一行变两行，首屏信息密度与 iOS 有明显差异。若手机宽度确实不足，可保留响应式两行，但需要按 iOS StatItem 字体和间距重排。
- P1：底部复制 action bar 缺少图标 label 与折叠态，功能对齐但视觉系统未完全对齐。
- P1：空状态缺少图标。
- P2：Status section 字体层级偏大。

## Settings

### iOS行为/视觉

- 使用 `List(.insetGrouped)`，section header “设置” 为 title2 bold。
- 配对电脑卡：58x58 圆角图标块，`desktopcomputer` SF Symbol，右侧 `ConnectionPill`。
- SectionCard 圆角 26，横向 padding 22、纵向 6，有浅色 stroke/highlight/shadow。
- 行内分隔线从 icon 后开始，leading 54。
- 行图标使用 SF Symbols，38x38、圆角 12。
- 行按钮是 compact pill/detail pill。

### Android当前

- 使用 Column + LazyColumn 手写设置页，不是 inset grouped list。
- 配对电脑卡结构接近，但图标是 Material Link，不是 desktop computer。
- Section 使用 `SeqraPanel` 圆角 16，row 间没有 iOS divider。
- 行图标 38x38 圆角 12 已接近。
- 行操作按钮使用 Material `Button` / `OutlinedButton`。
- 配对弹窗为 Material `AlertDialog` + `OutlinedTextField`。

### 差异

- P1：Settings section card 圆角、padding、shadow 与 iOS inset grouped card 不一致，设置页仍明显 Android。
- P1：行分隔线缺失，iOS 的 grouped list 层级和密度没有完全复刻。
- P1：Material Button/OutlinedButton/AssistChip 残留明显，应该统一为 Settings pill/control vocabulary。
- P2：配对电脑图标语义不同：iOS 是 desktopcomputer，Android 是 Link。
- P2：Section title 字体接近但位置、top/bottom padding 与 iOS 仍需截图微调。

## SeqraTheme / Component System

### iOS行为/视觉

- Palette 包含 app background gradient、card background gradient、tab bar background、glass stroke、highlight stroke、control surface 等层级。
- 产品视觉依赖叠层：base surface + translucent overlay + stroke + subtle shadow。
- 控件圆角并非单一：TaskCard 16、date bar 14、SettingsCard 26、TabBar 29、pill/capsule。

### Android当前

- 已建立 `SeqraColors`、`SeqraSpacing`、`SeqraRadius`、`SeqraTypography`。
- 仍依赖 Material `ColorScheme`、`Typography`、`Shapes`。
- 背景和 card surface 主要为单色 token。
- 通用组件层尚未覆盖 iOS 的 compact popover、segmented control、capsule text button、settings row divider、liquid action bar 折叠态。

### 差异

- P1：组件系统仍不够完整，页面只能回退到 Material 默认控件，导致 Dashboard/Todo/Today/Summary/Settings 的视觉残留持续出现。
- P2：Typography 数值已接近，但 section title/caption/status/count 等语义样式还未被抽成明确 token，页面间使用 `titleMedium/bodyMedium` 容易偏大。
- P2：缺少 iOS surface layering token，后续微调会反复在页面内手写。

## Material Residue Inventory

- P1：Dashboard：`IconButton`、`FilterChip`、`AlertDialog`、`OutlinedTextField`。
- P1：Todo：`IconButton`、`DropdownMenu`、`DropdownMenuItem`、`FilterChip`、`AlertDialog`、`OutlinedTextField`。
- P1：Today：`TextButton`、`ModalBottomSheet`、`OutlinedTextField`、`ListItem`。
- P1：Summary：`SeqraTopBar`/TopAppBar、`FilterChip`、`TextButton`。
- P1：Settings：`Button`、`OutlinedButton`、`AssistChip`、`AlertDialog`、`OutlinedTextField`。
- P2：TaskCard：Material `Card` 和 Material Icons 仍可见，但尺寸已基本对齐。

## Icon System

### iOS行为/视觉

- 全部使用 SF Symbols，图标尺寸和字重按场景控制：Tab 18 semibold，empty state 40 light，settings row 21/29 semibold，metadata caption2 semibold。

### Android当前

- 使用 Material Icons。
- 部分图标语义接近，但视觉语言不同：`CalendarToday`、`Folder`、`Person`、`Link`、`Sort`、`Search`、`Add`、`CloudDownload` 等均是 Material 轮廓/填充节奏。

### 差异

- P1：Settings、BottomNav、Toolbar icon 的 Material 感最明显，会影响产品第一感知。
- P2：TaskCard metadata icon 差异更细，但在高密度列表中会造成 Android 与 iOS 卡片扫读节奏不同。

## 建议后续处理顺序

1. P0：Today 卡片默认态移除显式“从今日移除”按钮，改为与 iOS 一致的隐藏式 row action 视觉。
2. P0/P1：BottomNavigation 从全宽 Material 底栏收敛到 iOS liquid floating/collapsible shell。
3. P1：抽取 Android 统一组件：SeqraCircleIconButton、SeqraCompactPopover、SeqraSegmentedControl、SeqraCapsuleButton、SeqraEmptyState、SeqraSettingsRow/Divider。
4. P1：Dashboard/Todo/Today/Summary 替换 Material chips/menu/text buttons/date bar。
5. P1：Settings 改为 iOS grouped list/card/row vocabulary。
6. P1：TaskCard 背景合成改为 card surface + note wash，而不是整卡实色 preset。
7. P2：统一 icon 视觉策略，优先处理 BottomNav、toolbar、Settings，再处理 TaskCard metadata。

