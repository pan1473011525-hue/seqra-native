# Android Phase 2.4 Responsive UI Audit

## Scope

审计 Android Compose UI 的窗口宽度适配、固定尺寸、按钮视觉尺寸与点击热区、内容最大宽度、Liquid Bar、Popover、Dialog 和表单布局。未修改 Server、iOS、Windows、同步协议、数据库或任务模型。

## Current Device Baseline

- 基线：`772d4753 feat(android): add qr pairing and discovery boundary`
- 手机：AQMFQCNV7TEIG6PR，可安装并启动；用户反馈按钮、胶囊、间距和卡片偏大。
- 小米平板：当前视觉基本正常，需防止 Compact 修复回归。
- 当前没有 Window Size Class 或集中式响应式 token。

## Root Cause

未发现 `Modifier.scale`、全局 `graphicsLayer` 缩放、设备型号判断或 density/fontScale 覆盖。手机偏大的真实根因是：所有页面共用 `SeqraSpacing.lg/xl` 与同一套按钮 padding、Liquid Bar 高度、TaskCard padding 和标题字号；同时多个页面使用 `fillMaxWidth()`，平板上调出的尺寸直接落到 Compact 窗口。解决方向是窗口等级 + 集中 token + 内容最大宽度，而不是全局缩放。

## Fixed Size Inventory

| 文件 / 组件 | 当前值 | 手机表现 | 平板表现 | 风险 | 推荐 token | 优先级 |
|---|---:|---|---|---|---|---|
| `ui/components/SeqraComponents.kt` / `SeqraLiquidBar` | 展开 56dp、折叠 54dp、内边距 5dp | 底栏偏高，展开态占宽过多 | 基本正常 | P1 | `liquidBarExpandedHeight`, `liquidBarCollapsedSize` | P1 |
| `ui/components/SeqraComponents.kt` / `SeqraLiquidTabBar` | item 46dp、icon 18dp | Tab 视觉偏厚 | 正常 | P1 | `liquidBarItemHeight`, `iconVisualSize` | P1 |
| `ui/components/SeqraComponents.kt` / `SeqraCapsuleButton` | 14/8dp padding，默认无统一 min height | 胶囊尺寸不稳定，短文字显得大 | 可接受 | P1 | `buttonVisualHeight`, `buttonMinTouchHeight` | P1 |
| `ui/components/SeqraComponents.kt` / `SeqraCircleIconButton` | 42dp | 点击热区低于 48dp，视觉块偏大 | 可接受 | P1 | 48dp touch + 32–36dp visual | P1 |
| `ui/components/SeqraComponents.kt` / Popover | 8dp shadow，内容无宽度 token | 选项可能越界或过宽 | 正常 | P1 | `popoverWidth` / safe width | P1 |
| `ui/navigation/SeqraNavHost.kt` | bottom padding `56dp + inset + 8dp`，左右 24dp | 与 Compact bar 不匹配 | 正常 | P1 | responsive bottom safe space | P1 |
| `ui/dashboard/DashboardScreen.kt` | 页面左右 `20dp`，顶部工具 Row 单行 | 搜索、排序、新建拥挤 | 正常 | P1 | compact 12dp + wrapped header | P1 |
| `ui/today/TodayScreen.kt` | 页面左右 20dp，状态/操作同一 Row | 状态文本挤压操作区 | 平板宽度足够 | P1 | compact header wrap | P1 |
| `ui/todo/TodoScreen.kt` | 列表左右 20dp，多组筛选 | 首屏内容被筛选区消耗 | 正常 | P1 | compact spacing | P1 |
| `ui/summary/SummaryScreen.kt` | 6 个统计 item 等权一行 | 手机统计项过窄 | 平板正常 | P1 | Compact 2–3 列/换行 | P1 |
| `ui/settings/SettingsScreen.kt` | 16dp section padding，多个 action row | 操作行臃肿 | 正常 | P1 | compact row/card tokens | P1 |
| `ui/editor/TaskEditorScreen.kt` | 日期、状态等 Row 等权布局 | 小屏可能压缩输入内容 | 平板正常 | P1 | Compact 单列 | P1 |
| `ui/detail/TaskDetailScreen.kt` | 多个双列 metric Row | 小屏长文本易拥挤 | 正常 | P1 | Compact 单列/换行 | P1 |
| `ui/pairing/SeqraQrScanner.kt` | Preview fillMaxSize，无扫描框 token | 手机缺少明确、适中的扫描框 | 平板可接受 | P2 | available width based frame | P2 |

## Typography Inventory

`SeqraTheme.kt` 集中定义了 `22/17/15/14/12/10sp`，未发现 fontScale 覆盖。问题不是系统字体缩放，而是页面标题普遍使用 `headlineMedium/titleLarge`，与偏大的 spacing 和控件叠加后使 Compact 首屏密度过低。建议保留 body 字体稳定，只在 Compact 收紧 page title、metadata、pill 和 button token；不改变用户系统字体缩放能力。

## Spacing Inventory

现有全局 token 为 `4/8/12/16/20/24dp`，但 Dashboard、Today、Settings 等大量直接使用 `lg/xl`。Compact 推荐页面左右 12dp、section 12dp、item 8dp；Medium 20/16/12dp；Expanded 24/20/16dp。所有 bottom safe space 由根层统一提供。

## Button Inventory

现有 `SeqraCapsuleButton` 和 `SeqraCircleIconButton` 把视觉背景与点击区域合并，且 Circle 为 42dp。应统一为至少 48dp 触摸容器，内部视觉尺寸按窗口等级缩小；图标按钮继续提供 contentDescription。短文字不能自动变成大圆块，长文字允许换行或安全截断。

## Liquid Bar

`SeqraLiquidBar` 已是主 TabBar 和 Summary Action Bar 的共同外壳，且无 `Scaffold.bottomBar`。当前 expanded 使用父容器全部可用宽度，collapsed 固定 54dp。需要加入 Compact/Medium/Expanded max width、height、item height 和内容 padding token；Expanded 必须限制最大宽度并居中/右对齐，不随平板无限拉长。

## Dashboard

顶部搜索、排序、新建目前在同一 Row，完成筛选在列表 section header 中。Compact 风险是操作拥挤和 popover 固定内容无安全宽度；应允许 header 分两行，完成筛选保持 trigger anchor，popover 宽度不超过安全窗口。

## Today

标题、同步状态、总结、添加按钮共用顶部 Row；同步失败时会进一步挤压。Compact 应让同步状态成为紧凑第二行或状态条，上移/下移保持 48dp 热区但降低视觉图标尺寸。

## Todo

筛选、搜索和 deadline 分组均为完整宽度。Compact 应收紧筛选高度与间距，避免首屏被筛选控件占满；分组标题保持可读。

## Summary

六个 SummaryStat 等权排列在同一 Row，Compact 长标签和数字存在压缩风险；建议 Compact 使用可换行的 2–3 列布局，Summary Action Bar 继续使用统一 Liquid Bar。

## Settings

Settings 使用多个 `SeqraPanel/SeqraSurface` 和 row action。Compact 风险集中在已配对电脑、历史 profile、配对入口和解除配对，建议收紧卡片 padding，URL 使用可换行/省略，次要操作使用 compact 视觉但保留热区。

## Editor and Detail

TaskEditor 日期和部分状态项使用等权 Row；TaskDetail 有多组双列 metric。Compact 应切单列或允许换行，避免修改业务逻辑。

## Pairing and Scanner

Pairing Dialog 当前使用 24dp 外边距和 fillMaxWidth，手机尚可但应增加 max width token；Scanner 当前 camera preview 全屏，没有独立扫描框，属于 P2 视觉收口。

## Popovers

Popover 已使用真实 anchor bounds，但 surface 没有 responsive max width，且 shadow 仍为 8dp。建议宽度 token + safe window clamp，并维持触发按钮 anchor。

## Sheets and Dialogs

表单和 Add sheet 的高度存在 `118/180/460dp` 等固定值。需保留滚动能力，将宽度改为窗口安全宽度与 max width 的组合；不在本阶段改变业务行为。

## Compact Risks

- P1：按钮和 Liquid Bar 的视觉尺寸偏大。
- P1：Dashboard/Today 顶部 Row 在窄窗口拥挤。
- P1：Summary 六列统计不适合 Compact。
- P1：Editor/Detail 双列内容可能压缩。
- P2：Popover/Scanner/Sheet 缺少统一 max width。

## Medium Risks

600–839dp 分屏或小平板当前没有独立 token，可能既不够紧凑也不够舒适；需通过 Medium token 验证。

## Expanded Risks

多个 `fillMaxWidth()` 在 Expanded 会让表单、Liquid Bar 和 Settings 行无限拉伸；需增加内容最大宽度保护。

## P0

无。

## P1

集中响应式 foundation、按钮热区/视觉分离、Liquid Bar 尺寸、页面横向 padding、Dashboard/Today header、Summary 统计布局、Editor/Detail Compact 布局。

## P2

Scanner 扫描框、Popover/Dialog max width、旧 BoardScreen legacy residue、完整截图视觉回归。

## Proposed Token System

新增 `SeqraWindowInfo`（Compact `<600dp`、Medium `600–839dp`、Expanded `>=840dp`）与 `SeqraResponsiveDimensions`。根层提供 CompositionLocal；页面和组件只读取统一 token，不自行判断窗口宽度。

## Required Fix Order

1. Window foundation 与 token。
2. Content max width 与根 bottom safe space。
3. Button/icon visual size 与 48dp touch target。
4. Liquid Bar。
5. Dashboard/Today/Todo/Summary/Settings。
6. Editor/Detail/Popover/Dialog/Scanner。
7. 18 项以上纯逻辑响应式测试、lint/build、设备 smoke test 与平板回归。
