# Android Phase 2.4 Responsive UI System

## Problem

Phase 2.3 后手机上按钮、胶囊、间距、卡片和底栏显得偏大，而小米平板已有视觉基本正常。问题来自平板规格直接复用和页面缺少内容宽度约束，不是 Android density 或字体缩放错误。

## Why Global Scaling Was Rejected

没有使用 `Modifier.scale`、全局 `graphicsLayer`、density 覆盖、fontScale 覆盖、设备型号判断或设计稿比例缩放。全局缩放会同时破坏文字可读性、48dp 触摸热区、Popover anchor、系统 inset 和平板布局。

## Window Size Classes

统一实现位于 `ui/theme/SeqraResponsive.kt`：

- Compact：`width < 600dp`
- Medium：`600dp <= width < 840dp`
- Expanded：`width >= 840dp`

根层 `SeqraResponsiveRoot` 通过 CompositionLocal 提供 `SeqraWindowInfo` 和 `SeqraResponsiveDimensions`。窗口宽度来自当前 Compose configuration，支持横竖屏、分屏和可调整窗口更新；页面不重复读取配置或硬编码断点。

## Responsive Tokens

`SeqraResponsiveDimensions` 集中管理页面 padding、section/item spacing、card padding、button visual height、48dp touch target、icon visual/touch size、Liquid Bar 尺寸、内容/表单/Dialog/Popover 最大宽度。

Compact 使用更紧凑的视觉规格；Medium 作为分屏/小平板过渡；Expanded 保持平板舒适密度。

## Content Width Strategy

`SeqraResponsiveContent` 位于根 NavHost 内容层：Compact 填满可用宽度，Expanded 使用最大内容宽度并居中，避免列表、Settings、表单和 Liquid Bar 无限拉伸。Liquid Bar 另有独立最大宽度 token。

## Button Visual Size vs Touch Target

`SeqraCircleIconButton` 使用至少 48dp 点击容器，内部视觉圆形按窗口等级为 32/34/36dp。`SeqraCapsuleButton` 使用至少 48dp 点击高度，内部胶囊视觉高度按 Compact/Medium/Expanded 为 34/38/42dp。图标按钮保留 contentDescription；没有为了热区把视觉背景强制放大。

## Typography

保留系统字体缩放能力，不覆盖 `fontScale`。body 文本保持稳定，仅通过紧凑 spacing、按钮视觉高度、图标和页面布局降低 Compact 密度；没有把所有字号机械乘以比例。

## Liquid Bar

主 TabBar 与 Summary Action Bar 继续复用 `SeqraLiquidBar`。Expanded 最大宽度 560dp、展开高度 56dp；Medium 最大宽度 500dp、高度 54dp；Compact 最大宽度 320dp、高度 50dp。折叠圆形尺寸为 54/52/50dp，仍位于系统 gesture inset 上方，内容底部 padding 使用最大展开高度。

## Dashboard

页面与列表横向 padding 改为响应式 token；Compact 使用 12dp，Expanded 使用 24dp。顶部操作继续保留搜索、排序、新建和完成筛选，不改变业务或导航；Popover 继续使用 trigger anchor。

## Today

页面和列表 padding、item spacing 改为响应式 token。上移/下移仍保留 48dp 点击热区，视觉图标随 Compact token 收紧；同步状态、任务总结和添加动作逻辑不变。

## Todo

待办列表横向 padding 与组间距改为响应式 token，筛选和排序逻辑不变。根层最大内容宽度避免平板横屏无限拉伸。

## Summary

统计区在 Compact 改为三列两行，在 Medium/Expanded 保持六列；周期控制和统一 Summary Liquid Action Bar 保持原功能与复用关系。

## Settings

Settings 列表使用响应式横向 padding 和间距；配对 Dialog 与确认 Dialog 使用窗口等级 max width，历史 profile、解除配对和二维码流程不变。

## Pairing

Scanner 的二维码框使用 `min(availableWidth - 48dp, 280dp)` 的正方形约束，不依赖设备型号或固定平板尺寸。Camera Preview 仍全屏，扫描框和底部取消按钮独立布局。

## Editor and Detail

Editor Compact 将开始/截止日期由双列改为单列；Detail Compact 将 metric 信息由双列改为单列。表单保持可滚动，业务字段、保存、编辑和删除逻辑不变。

## Compact Layout

目标是更紧凑的按钮视觉、12dp 页面边距、8dp item spacing、单列表单和可换行统计区；触摸热区仍不低于 48dp。

## Medium Layout

600–839dp 使用中间 token，适配小平板、折叠屏和分屏窗口；不复制 Compact 或 Expanded 的页面判断。

## Expanded Layout

保留平板舒适 spacing，内容和 Liquid Bar 使用最大宽度保护，避免横屏无限拉伸。

## Tablet Regression Protection

Expanded token 没有整体缩小现有平板视觉；只增加最大宽度和居中保护。需要在小米平板竖屏、横屏和分屏进行人工视觉回归。

## Tests

新增 `SeqraResponsiveTest` 19 项纯逻辑测试，覆盖 360/393/599/600/700/839/840/1280dp 断点、三档 token 顺序、48dp 热区、Liquid Bar 限宽、Dialog 限宽、Expanded 内容 max width 和 Compact 布局规格。与既有测试合计 69 项。

## Device Test Checklist

设备 A：AQMFQCNV7TEIG6PR。需人工检查 Dashboard、Today、Todo、Summary、Settings、Pairing、Editor、Detail、Liquid Bar、Popover、横屏和最后一条任务安全空间。

设备 B：小米平板。需人工检查四 Tab、内容居中、Settings/Editor 宽度、Liquid Bar、Popover 锚点和横屏。

结果未由自动构建推断；未人工确认项必须标记 `NOT TESTED` 或 `PARTIAL`。

## Known Limitations

本阶段未加入截图自动化视觉回归，未实现完整双栏桌面级 Android 布局，未实现折叠屏专属双屏模式，也未新增深色模式设计。

## Deferred Items

深色模式专门收口、桌面级 Android 双栏布局、完整双栏平板体验、折叠屏双屏模式、截图自动化视觉回归系统延期到后续阶段。
