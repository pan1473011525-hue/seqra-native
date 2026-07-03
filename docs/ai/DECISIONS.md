# Decisions

## ADR-001 macOS 主数据源使用 SQLite

决定：macOS 端主数据源使用本地 SQLite。
原因：Seqra 是本地优先排期工具，需要离线可用、快速读写、可备份和可恢复。
影响：macOS UI 应通过 repository / store 层读写 SQLite，不应绕过数据层直接操作临时 JSON。

## ADR-002 产品保持本地优先

决定：Seqra 以本地优先为核心方向。
原因：目标用户需要轻量、可靠、低干扰的个人/小团队排期工具，本地数据安全感和可控性优先。
影响：跨设备能力优先走 LAN sync；云同步不是当前默认路径。

## ADR-003 局域网同步优先于云同步

决定：当前同步方向是 macOS 启动 LAN server，iOS 通过配对后在局域网内 pull/push。
原因：可以在不引入云账号和外部服务的情况下完成电脑与手机之间的数据流转。
影响：需要维护 pairing、health、syncGuardVersion、server 打包和本地网络可达性。

## ADR-004 planner 日期字段使用 yyyy-MM-dd

决定：`start_date` 和 `due_date` 是 planner day 字段，使用 `yyyy-MM-dd`，不作为 ISO timestamp。
原因：这些字段表达任务周期日期，不表达具体时刻；使用 timestamp 曾导致 round-trip 后日期漂移到当前日期。
影响：desktop、iOS、server 三端 DTO 和 API 都必须保留 day-first 解析/输出。

## ADR-005 iOS 不覆盖桌面专属卡片字段

决定：iOS 正常任务 push 不应提交或覆盖 desktop-only 的 `note_color` 和 `sort_order`。
原因：手机端当前不编辑桌面卡片颜色和手动排序，发送默认值会破坏桌面排版。
影响：server 需要在 iOS payload 缺省或旧默认值场景下保留已有桌面字段。

## ADR-006 删除使用 soft delete / tombstone

决定：删除同步采用 `deleted_at` tombstone，桌面端进入回收站，不直接硬删除。
原因：降低跨设备误删风险，并与 macOS 已有回收站/保留策略兼容。
影响：iOS 删除、恢复、push、pull 和 pending delete queue 都要围绕 tombstone 处理。

## ADR-007 iOS 使用三栏底部导航

决定：iOS 当前移动端结构采用 `看板` / `待办` / `设置` 三栏底部导航。
原因：移动端需要比 macOS 更清晰地分离周期排期、截止待办和同步/设置操作。
影响：后续 iOS 功能应优先落在这三个主入口内，避免重新堆回单页 dashboard。

## ADR-008 UI 保持 restrained flat glass / liquid glass

决定：macOS 和 iOS 都保持轻量、克制的 flat glass / liquid glass 方向。
原因：Seqra 的产品气质是原生、稳定、可重复使用，不适合重玻璃拟物或营销式装饰。
影响：控件应轻、平、信息优先；避免过重阴影、过大渐变和低密度卡片堆叠。

## ADR-009 iOS Git 归属待确认

决定：待确认。
原因：当前 `ios/Seqra-iOS` 是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码；这会影响 diff、提交、回滚、PR 和交接方式。
影响：在决策完成前，后续 Codex 必须分别检查根仓库与 iOS 子仓库状态，不能只依赖根仓库 `git status`。

## ADR-010 Windows Tauri 当前不是本阶段主焦点

决定：当前文档入口聚焦 macOS + iOS + LAN sync；Windows Tauri 仍保留在仓库中，需要开发时再进入对应上下文。
原因：当前分支和最近工作集中在 iOS/desktop sync 与 1.4.1 包。
影响：不要在同步/iOS收尾任务中顺手改 Windows Tauri 业务代码。

## ADR-011 iOS 版本跟随产品版本

决定：iOS Xcode target `MARKETING_VERSION` 跟随 macOS/package 当前产品版本，已统一到 `1.4.1`。
原因：当前 iOS 是 Seqra 同步链路的一部分，而不是单独发布节奏的独立产品；保持版本一致能降低安装包、关于页和交接文档误判。
影响：后续产品版本升级时，需要同步检查 `package.json`、macOS Xcode/AppBrand、package script 和 iOS Xcode project。

## ADR-012 iOS 冲突先走最小人工解决流程

决定：iOS version conflict 先在设置页提供冲突数量和单条处理入口，支持“用电脑版本”或“保留手机”。
原因：先保证冲突不会只停留在状态文本里，用户至少有明确出口；字段级 diff 和批量处理可在后续迭代补齐。
影响：选择电脑版本会重新拉取并应用桌面任务；选择保留手机会把任务标为 pending update，下一次推送会覆盖电脑端。

## ADR-013 iOS 详情页与编辑页分工

决定：iOS 任务详情页用于查看和快速动作，编辑页用于完整字段修改。
原因：任务卡点击后的详情页如果承载完整表单，会和编辑页重复，降低路径清晰度；日常使用更需要先看完整信息，再做少量快速推进。
影响：详情页保留快速改状态和便签更新，点击“应用调整”后进入待推送；标题、模块、负责人、优先级、日期、卡片颜色等完整字段修改统一进入编辑页。

## ADR-014 Android 使用原生 Kotlin + Jetpack Compose

决定：Android 手机端使用原生 Kotlin + Jetpack Compose + Material 3 重写，复用现有 LAN sync 协议，但不自动转换 Swift/iOS 代码。
原因：iOS SwiftUI/SwiftData 结构无法可靠直接转换为 Android；Android 端需要符合 Android 原生生命周期、状态管理、网络和存储方式。
影响：Android 第一阶段优先实现保存电脑地址、健康检查、拉取任务、推送任务和同步状态反馈；不得引入云同步、账号体系或 Web 端，后续再补 Room 缓存、二维码配对、冲突详情和 flatglass/liquid 视觉 polish。
