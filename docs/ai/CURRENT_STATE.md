# AI Current State

> 2026-08-31 / Seqra 2.4.0 当前态：macOS、iOS、根 package 与 Node/Express server 已统一到 2.4.0（build 240）。桌面管理面仅监听 `127.0.0.1:3100` 并要求本机随机令牌；LAN 使用独立 HTTPS 端口 3101、二维码证书 SHA-256 固定、设备签名、时间窗和持久化 nonce 防重放；同步协议固定 v5。iOS 普通拉取改为保留待上传/冲突/未同步数据的合并流程，危险全量覆盖移入高级设置并在执行前备份 SwiftData 与队列。SwiftData 启动失败改为恢复界面，不再崩溃或静默删库。两端已补动态字体/响应式布局、稳定底栏、VoiceOver 语义和六主题 WCAG AA 对比度验证。iOS 代码当前真实路径为 `seqra-ios/` 独立仓库。下方 1.x/早期阶段记录仅作历史背景，不再代表当前发布状态。

## 项目

- 名称：Seqra / 序格
- 类型：本地优先工作排期工具
- 平台：当前主力为 macOS SwiftUI；已有 iOS SwiftUI/SwiftData + LAN sync；正在新增 Android Kotlin + Jetpack Compose 手机端；仓库内也保留 Windows Tauri 版本和 Node LAN server
- 核心方向：个人或小团队本地排期、任务周期视图、便签式任务卡、本地 SQLite、局域网同步

## 当前开发重点

当前重点是稳定 macOS + iOS 局域网同步链路，并搭建 Android 原生端第一阶段同步能力。后续新会话应优先读取本文件、`docs/ai/NEXT_ACTIONS.md`、`docs/ai/KNOWN_ISSUES.md` 和 `docs/ai/DECISIONS.md`，不要默认加载完整 archive。

## 当前已完成

- macOS 原生应用使用 SwiftUI + SQLite。
- macOS 支持周/月/季度/全览排期、模块、负责人、状态、优先级、卡片颜色、便签、回收站和备份。
- **Mac 今日任务看板已完成**：`daily_task_placements` 数据层 + 侧边栏入口 + 日期切换 + 添加/移除/重添加 + 拖拽排序 + 卡片颜色继承(NoteColor) + 便签显示 + 点击编辑 + 稳定性补丁(事务/错误区分/软删除恢复)。
- **Mac 今日任务看板 + 任务总结 MVP 已合并 main**：分支 `feature/daily-board-and-summary` 已通过 `--no-ff` 合并进 `main`，main HEAD 为 `05441ce1`，tag `daily-board-and-summary-mvp-merged` 指向该合并提交。最终版包含今日任务看板、任务总结、左侧「工作辅助」入口、顶栏/日期/周期控件 UI 规范化、中文名 `序格.app` 打包规范化。
- **Mac 任务总结 MVP 已完成**：侧边栏入口 + 周/月/季度/年度周期选择弹窗 + 日期范围显示 + 状态统计与完成率 + 按状态分组任务列表(含未知状态兜底) + 点击任务编辑 + 复制汇报文本 + 复制 Tab 分隔表格 + 边界稳定性(空字段、长文本、跨年、编辑刷新)。
- **iOS 今日任务看板只读阶段已完成**：Mac 端 `daily_task_placements` 通过 LAN server 返回给 iOS；iOS 解析后存入本地 JSON 文件；`TodayScreen` 按日期展示任务卡片，支持日期切换、点击卡片打开任务详情编辑、便签摘要、空状态。iOS 暂不支持添加、移除、排序、双向同步。
- macOS package/app 版本已推进到 `1.5.1`。

## 正在做

- iOS 任务总结只读阶段收口：文档更新、构建验证、准备合并 main。

## 当前未完成

- **Mac 任务总结后续**：CSV 文件导出（UTF-8 BOM 兼容 Excel）、Excel 模板导出、自定义汇报模板。
- **iOS 今日任务写入**：添加、移除、排序功能未实现；iOS → Mac daily_task_placements 双向同步未实现。
- **iOS 任务总结只读阶段已完成**：今日页右上角胶囊入口 → SummaryScreen（二级页，进入后隐藏主底栏）；周/月/季/年周期切换 + 前后翻页；本地统计（总计/已完成/推进中/规划中/待开始/完成率）；按状态分组任务列表（复用 TaskCard，点击进详情）；底部操作栏（复制汇报文本/复制表格，对齐主底栏展开/收缩交互）。不显示「其他」。分支 `feature/ios-summary-entry`，待合并。
- **DailyTaskPlacement 存储方案**：iOS 端当前为 Codable struct + JSON 文件缓存；实现写入前需确定是否迁移为 SwiftData @Model 或继续 JSON 文件方案。
- Node LAN server 已支持 pairing、tasks、sync、health 等同步接口。
- macOS 打包脚本会把 sync server、server dependencies 和 Node runtime 嵌入 app 包，并排除 `server/data`。
- iOS 项目已存在于 `ios/Seqra-iOS`，使用 SwiftUI + SwiftData。
- iOS 当前 UI 为 `看板` / `今日` / `待办` / `设置` 四栏底部导航。
- iOS 已支持配对、拉取、推送、删除 tombstone、回收站恢复、任务详情、任务编辑器和部分设置页。
- iOS 真机删除推送已完成一次端到端验证：`iOS删除同步验收 2026-07-01 17:44` 从 iPhone 删除并推送后，Mac server/SQLite 写入 `deleted_at=2026-07-01T09:45:11Z`，`sync_events` 记录 iPhone delete。
- iOS 通知设置已接入系统通知授权、截止日期提醒调度和关闭后取消已排提醒；已完成构建、真机安装、启动和手机端手动验收。
- iOS Xcode target `MARKETING_VERSION` 已跟随 macOS/package 统一到 `1.4.1`。
- iOS 同步冲突处理已从最小入口升级为可对比字段差异、单条/批量处理；保留手机版本后会自动推送到电脑。已完成 Xcode 构建、真机安装并启动到 iPhone `卤鸡爪`。
- iOS 已修复“先从电脑拉取，随后双端修改同一任务，再从手机推送后该任务在手机端看起来消失”的显示问题：本地 SwiftData 任务现在覆盖拉取缓存，推送冲突 rejected 的任务会从 pulled cache 移除。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 已修复“手机端编辑任务后点击推送显示没有待推送更新”的问题：编辑器和详情完成动作现在会先按任务 id 解析到 SwiftData 持久任务，必要时从拉取缓存复制一份入库，再标记 `pendingUpdate`。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 针对上述问题继续加固：新增 `PendingUpdateQueue`，普通编辑、创建、恢复、完成都会写入待推送快照，推送 payload 会合并 SwiftData、待删除队列和待更新队列；推送成功或冲突返回后清除对应更新快照。已完成 generic iOS build、签名 generic iPhoneOS build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 已修复“推送结果显示 1 项冲突，但同步冲突入口为空”的问题：当 rejected 冲突来自 `PendingUpdateQueue` 快照时，push 结果处理前会先把该任务 materialize 回 SwiftData，再由 `applyPushResult` 标记为 `conflict` 并保存电脑端快照。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 继续加固同步冲突入口：新增 `PendingConflictQueue`，设置页同步冲突入口现在合并 SwiftData conflict 和 pending conflict snapshots；rejected 判断也放宽到 `reason/status` 为 conflict/version_conflict 或带有 client/server version。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 同步冲突已加入设置页自动预检：进入设置页会主动拉取电脑端任务，比对本机待推送变更并自动标记冲突；已有冲突缺少电脑端快照时会自动用桌面当前任务回填对比数据。冲突处理按钮文案统一为“保留电脑版本 / 保留手机版本”。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 已修复杀掉后台再打开后看板/待办为空、进入设置页后才恢复的问题：上次拉取/预检得到的任务会写入本地展示缓存，启动时先恢复缓存；旧版本首次升级后若缓存为空且已配对，会静默从电脑端拉取一次填充首屏。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 任务详情页与编辑页分工已收口：任务卡点击进入详情页，用于查看完整信息和快速推进状态；完整字段修改仍通过“编辑完整信息”进入编辑页。详情页快速状态更新会写入 SwiftData、`PendingUpdateQueue` 和展示缓存，等待下一次推送到电脑。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 同步冲突差异对比继续加固：手机推送收到 version conflict 后，会立刻尝试重新拉取电脑端任务补齐电脑快照；打开同步冲突页时也会再次补齐缺失快照。离线编辑仍先进入本地待推送队列，联网后再补对比快照或推送，不会因为离线时拉不到电脑快照而丢失待推送。
- iOS 任务详情页进一步调整为“状态 + 便签”快速草稿：用户在四个状态按钮里选择状态、直接编辑便签，再点“应用调整”写入本地待推送；底部不再放“完成任务”单独动作。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 任务卡元信息密度已微调：看板/待办任务卡日期展示改为 `yy-M-d`，例如 `26-7-12`；元信息图标和文字间距收紧。该改动只影响任务卡 UI 展示，不改变同步、存储或编辑器日期格式。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 列表-详情-状态更新链路已完成手机端验收：看板/待办任务卡、详情页状态与便签快速应用、返回列表刷新、任务卡紧凑元信息均确认一致，无需新增待办页规则。
- iOS 动效与交互体验第一轮已完成代码接入、iPhone signed build、`devicectl` 安装和启动：顶部看板周期按钮与待办筛选按钮统一为滑块选中态；底栏收起/展开改为当前 tab 图标共享元素向右侧圆形按钮收纳/回位，文字渐隐；任务卡、详情页、列表变化与设置同步按钮增加轻量动效/触感。
- iOS 动效细节已按 Liquid Glass/产品 UI 的减法方向继续收口：普通点击底栏切换时只保留选中滑块移动，图标和文字不再做跳动/缩放；顶部看板周期和待办筛选选中态已从 matched geometry 改为直接计算位置的胶囊滑块；底栏收起不再整体缩放，只做轻量右移淡出并保留当前 tab 图标连续性。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`，等待手机端体验确认。
- iOS 顶栏/底栏滑块已进一步对齐 macOS 端 `SlidingSelectionBackground`：动画曲线使用 macOS `SeqraMotion.selection` 对应的 `.easeOut(duration: 0.16)`，滑块按 `selectedIndex` 而不是 enum/object 触发动画，分段宽度与 inset 计算方式也贴近 macOS。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 设置二级页面已隐藏主底栏：从设置进入同步冲突、回收站、通知设置、关于我们时，底栏会退出并释放底部空间；返回设置首页后恢复底栏。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 暗色模式已完成重绘：基础背景改为更亮的雾灰暗色系，蓝色主按钮/滑块在暗色模式下切换为对齐 macOS 暗色主题的青色，任务卡、底栏、分段控件、设置页卡片、详情页、编辑页和弹出菜单统一接入 adaptive surface/text token，清理固定浅色材质造成的低可视性问题。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- 同步链路已修复日期字段漂移问题：planner date 使用 `yyyy-MM-dd`，timestamp 使用 ISO。
- 同步链路已防止 iOS 覆盖 desktop-only 的 `note_color` 和 `sort_order`。
- iOS UI 已按 restrained flat glass / liquid glass 方向多轮打磨，并已补齐暗色模式的雾灰背景、青色强调色和主要页面可视性。
- **iOS 今日任务看板只读阶段已完成**：Mac 端 `daily_task_placements` 通过 LAN server `GET /api/v1/tasks`（含 `wal_checkpoint(RESTART)`）返回给 iOS；iOS 解析后存入本地 JSON 文件 `Documents/seqra_daily_placements.json`；`TodayScreen` 按日期展示任务卡片，支持日期切换、点击卡片打开任务详情编辑、便签摘要、空状态。**DailyTaskPlacement 在 iOS 端是 Codable struct，不是 SwiftData @Model。iOS 目前只读展示 Mac 今日任务，不支持添加、移除、排序、双向同步。**
- Android 原生项目骨架已新增到 `android/`，采用 Kotlin + Jetpack Compose + Material 3 + ViewModel/StateFlow + Coroutines + OkHttp + DataStore；没有自动转换 Swift 代码。
- Android 第一阶段已按现有 LAN 协议接入保存电脑地址、测试 `/health`、拉取 `/api/v1/tasks?includeDeleted=1`、推送 `/api/v1/sync/push` 和同步状态反馈；设置页包含已配对电脑、配对电脑、拉取任务、推送到电脑、同步冲突、回收站、外观设置入口。
- Android 真实同步闭环已完成基础版本：配对电脑弹窗可输入 IP/端口并持久化到 DataStore，设置页显示真实 `IP:端口`；连接检测使用 `/health`；拉取任务成功后写入共享 `TaskRepository.tasks` StateFlow，看板和待办自动刷新真实任务；推送通过现有 LAN API `/api/v1/sync/push` 并显示成功/失败反馈。
- Android 已新增任务详情页：看板/待办任务卡可点击进入详情，详情页展示完整任务字段，并支持本地编辑状态和便签；进度由状态表达，内部 `progress` 仅作为接口兼容字段随状态映射生成。编辑写回共享 `TaskRepository.tasks` StateFlow 并标记待推送。设置页 Snackbar 已消费一次性反馈，切 Tab 回来不会重复播放旧成功提示。
- Android 已加入最近任务缓存：使用 DataStore + JSON 保存任务快照，启动时优先恢复缓存，没有缓存或解析失败才回到 mock；拉取成功、本地创建/编辑、推送结果都会更新缓存。待推送状态来自任务 `syncStatus`/`needsPush()`，可随缓存跨重启保留。
- Android 真机 LAN 同步验收文档位于 `docs/android-lan-sync-test.md`，覆盖同网段、Mac 服务启动、手动 IP/端口配对、连接测试、拉取、详情编辑、推送、电脑端验证和常见失败原因；扫码/自动发现配对尚未实装。
- Android 构建环境已安装为用户级共享环境，JDK/Android SDK/Gradle 可被其他项目复用；`gradle assembleDebug` 已通过，产物为 `android/app/build/outputs/apk/debug/app-debug.apk`。
- Android 产品壳子已拆出 model/local/remote/repository/navigation/board/todo/settings/components 边界；三栏底部导航固定为看板、待办、设置；看板页有周期切换和任务卡片，待办页有筛选和截止日期分组，设置页有配对电脑和同步入口。

## 正在做

- iOS 今日任务只读阶段收口：文档更新、分支合并准备。

- 文档结构重构：长历史归档，根目录文档保留当前态，新增 AI 接手入口。
- 明确 iOS 子项目 Git 边界，避免后续 Codex 只看根仓库状态而漏掉 iOS 变更。
- 继续围绕 Android Gradle 构建验证、LAN sync 真机联调，以及 iOS/macOS 同步可靠性做收尾。

## 当前未完成

- `ios/Seqra-iOS` 是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码；未来归属待确认。
- iOS 通知设置已完成代码接入、构建、真机安装、启动和手机界面验收。
- iOS 冲突处理差异对比、批量处理、保留手机后自动推送、冲突后任务不被拉取缓存遮蔽、编辑后待推送队列加固、push rejected 后同步冲突入口显示、pending conflict 独立兜底队列，以及冲突页/推送后补齐电脑端快照已完成代码接入、构建、真机安装和启动。
- iOS 删除同步已通过一次真机验收；后续仍建议补 Mac UI 自动刷新和 iOS 再拉取后的界面确认。
- macOS 登录项设置曾规避 `SMAppService.status()` 崩溃路径，真实 register/unregister 行为仍需验证。
- `README.md` 已更新到当前 `1.4.1` 和 LAN sync 状态。
- Android 当前已经完成 `gradle assembleDebug` 和 `git diff --check` 验证，APK 同步输出到 `安装包/Seqra-1.4.1-android-debug.apk`；2026-07-03 13:27 缓存增强构建版已通过 `adb install -r` 安装到设备 `AQMFQCNV7TEIG6PR`；后续继续做真机 LAN sync 实机联调和视觉精修。

## UI / 产品要求

- 产品气质：简洁、轻快、可靠，像原生 macOS/iOS 工具，不像营销页或重装饰 SaaS 仪表盘。
- macOS 当前视觉方向：flat glass / restrained glass，信息密度优先，任务卡颜色服务于分类和扫读。
- iOS 当前视觉方向：轻薄 flatglass/liquid 风格底栏和控件，避免重玻璃拟物。
- iOS 页面结构：`看板`、`今日`、`待办`、`设置` 四栏底部导航。
- iOS 今日：只读展示 Mac 今日任务，日期切换，空状态。
- iOS 看板：周期视图、搜索、排序、添加任务、任务卡。
- iOS 待办：按 deadline 组织，主要面向未完成任务。
- iOS 设置：配对、拉取、推送、主题、通知、关于、回收站。
- iOS 设置二级页面：回收站、同步冲突、通知设置、关于我们属于设置内局部任务，不保留主底栏。

## 技术状态

- macOS：SwiftUI、AppKit bridge、SQLite、Shell build/package scripts。
- iOS：SwiftUI、SwiftData、AVFoundation QR/pairing、URLSession sync。
- Android：Kotlin、Jetpack Compose、Material 3、ViewModel + StateFlow、Coroutines、OkHttp、DataStore；Room 预留为后续本地缓存方向。
- Server：Node.js、Express、better-sqlite3、LAN HTTP API。
- Windows：Tauri、React、TypeScript、Rust SQLite repository，当前不是本阶段主焦点。
- 数据源：macOS 本地 SQLite 是桌面主数据源；LAN server 写同一类 SQLite schema，服务同步。
- 同步方式：局域网配对后，iOS 和 Android pull/push 到 Mac 启动的 LAN server。
- 删除策略：soft delete / tombstone，桌面进入回收站。
- 日期策略：`start_date` / `due_date` 是 `yyyy-MM-dd` 日期，不是 ISO timestamp；iOS 任务卡可用 `yy-M-d` 做紧凑展示。
- Git 状态：根仓库和 `ios/Seqra-iOS` 子仓库需要分别检查。

## 当前下一步

1. 实际安装包回归测试：使用 `安装包/序格-1.5.1-arm64.dmg` 安装/覆盖安装，重点回归主界面、今日任务、任务总结、左侧入口、浅色/深色模式、复制操作和日期/周期切换。
2. Mac 任务总结后续可选：CSV 文件导出（UTF-8 BOM 兼容 Excel）或 Excel 模板导出。
3. iOS 任务总结已进入只读收口阶段：复制汇报文本、复制表格已完成；后续可选导出/模板化汇报。iOS 今日任务写入能力暂缓：添加、移除、排序、双向同步先不做。
4. 继续保留 Android/iOS 既有同步验收项；如切回移动端工作，先分别检查根仓库和 `ios/Seqra-iOS` 子仓库状态。
