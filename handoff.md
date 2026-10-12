# Seqra / 序格 当前交接文档

## 2026-10-12 — Mac 合入主线、Windows 同步交互

本地 `main@c548e75` 已包含 Mac 2.8.1 的独立提交 `72019d3`，不含 Windows 开发中的父提交。`codex/windows-2.8-desktop-parity` 已通过 `8f9bca5` 合并该主线，并同步五项交互，Windows 版本提升至 2.8.1。16 组浏览器测试 345 项、46 项编号逻辑检查及网络契约套件、Windows x64 原生检查通过，交叉构建安装器和完整便携包。详情见 `docs/verification/Seqra-Windows-2.8.1/README.md`。当前停留 Windows 开发分支；两条分支均未推送，Windows 开发代码未合入主线。Windows 真实设备运行仍待验收。

## 2026-10-12 — macOS 2.8.1 (285) 五项交互调整

mac 提交已单独合入本地 `main`（`72019d3`），未推送；未将 Windows 开发分支的父提交带入主线。今日日期文字回到今天、图标选日；详情“标记完成”改到右上角弱化展示，右下角为“完成编辑”；备注原位编辑不改变排版和滚动位置；详情原容器向上下展开为编辑表单；空间画布可隐藏已完成任务，并保留完整统计。263 项核心断言、13 项原生菜单检查、实机界面验证通过；最终 DMG 已只读挂载，版本/架构/签名及包内同步服务检查通过。交付 `安装包/序格-2.8.1-arm64.dmg` 和 `安装包/Seqra-2.8.1/序格.app`。其他客户端及已安装应用未修改。详情见 `docs/verification/Seqra-2.8.1-Mac-Interactions/README.md`。

## 2026-10-12 — 双端 2.8.0 主线整理

双端应用版本保持 2.8.0，macOS 构建号 284、iOS 构建号 283。本次统一根目录版本元数据和说明，并按用户授权将 iOS UI 分支合入其独立仓库 main，再分别推送两端 main。未重建安装包，未修改用户数据；原有技能改动、未跟踪设计稿和历史验证资料保留在本地。

## 2026-09-28 — 2.8.0 (284) 验收通过并合并主线

用户确认本轮 UI 重构验收通过，`codex/seqra-glass-ui` 的 5 个提交（截至 `6b84128`）已合入本地 `main`。交付版本及安装包保持 2.8.0 (284)；沿用该构建已通过的动画、核心、菜单、配对/TLS 与最终 DMG 生命周期验收。本次合并不改产品源码，保留主工作区原有技能、iOS 打包脚本及其他未提交文件；未推送远端。

## 2026-09-28 — 2.8.0 构建 284 翻转与同步服务修复

修复配对弹窗对内部任务翻转动画的取消；同步服务自动发现、复用与端口冲突恢复。核心动画插值、背景稳定、原生菜单及最终 DMG 配对/TLS/服务生命周期检查通过。主项目安装包已更新，未覆盖已安装应用或正式数据。详见 `docs/verification/Seqra-2.8.0-Flip-Sync-Fixes/README.md`。

## 2026-09-28 — 2.8.0 构建 283 配对弹窗补齐

已按 Penpot 第31张替换遗漏的旧配对弹窗，主项目同名 DMG 和中文应用已更新为283。完整核心与原生菜单回归通过；新增配对尺寸/居中/有效期检查，原生浅深色交互和截图二维码解码通过。报告：`docs/verification/Seqra-2.8.0-Pairing-UI/README.md`。正式数据未改动，仍在重构分支，未合并。

## 2026-09-28 — 2.8.0 构建 282 实测回归修复

已修复用户反馈的八项交互和外观问题，并补齐安装包遗漏的同步服务依赖。主项目同名 DMG 与 `Seqra-2.8.0/序格.app` 已替换为 282。237 项核心断言、13 项菜单检查、UI/数据边界、深色 UI 和画布遮挡交互通过；最终 DMG 内服务可实际生成配对码并通过 TLS 验证。详见 `docs/verification/Seqra-2.8.0-Interaction-Fixes/README.md`。正式数据未改动；仍在 `codex/seqra-glass-ui`，未合并。手机端真实联调和外部模型调用不在本轮已验证范围。

## 2026-09-28 — 2.8.0 构建 281 画布配色补充

画布底色及卡片表面按最新要求改用新版共享色板；几何布局仍保留。分支更多菜单支持六种预设颜色，以分支 UUID 保存在本机外观偏好，列表标记同步显示。验收与更新后的校验值见 `docs/verification/Seqra-2.8.0-Canvas-Colors/README.md`。主项目同名 DMG 和 `Seqra-2.8.0/序格.app` 已更新为构建 281。

## 2026-09-28 — macOS 2.8.0 UI 重构验收版

- 分支 `codex/seqra-glass-ui`，独立工作树 `~/.codex/worktrees/seqra-glass-ui/工作快速排期`，尚未合并 main。
- 以 `Seqra Mac · 全套界面设计` 为依据实现原生界面，版本 2.8.0 (280)；对应暖色外观为“米纸”。已保存的主题选择仍被尊重。
- 所有右侧栏均已去除，主画布代码按原逻辑冻结。详情卡在整个窗口中央翻转，独立滚动与键盘退出已验证。
- 主项目 `安装包/序格-2.8.0-arm64.dmg` 和 `安装包/Seqra-2.8.0/序格.app` 为正式 Release 打包产物，未覆盖已安装应用。
- 验收报告与原生截图：`docs/verification/Seqra-2.8.0-Glass-UI/README.md`。所有交互测试采用隔离测试数据；本次没有更改 iOS、服务端或存储格式。
- 未执行 Apple 公证；外部真实手机同步、真实模型服务调用未重新联调。系统原生菜单/确认框保留平台外观，非逐像素复制 Penpot。


更新时间：2026-07-03
当前分支：`feature/ios-desktop-sync`
当前版本：macOS/package 为 `1.4.1`；iOS Xcode target `MARKETING_VERSION` 已统一为 `1.4.1`；Android 骨架使用 `versionName = 1.4.1`
工作区状态：根仓库新增 Android 原生项目骨架与本次文档更新；`ios/Seqra-iOS` 是嵌套独立 Git 仓库，本次未修改 iOS 子仓库

## 一句话状态

Seqra / 序格当前主线是本地优先的 SwiftUI macOS 排期工具，已扩展到 iOS + 局域网同步，并开始 Android 原生 Kotlin + Jetpack Compose 手机端第一阶段。macOS 1.4.1 已包含 LAN sync server 打包、iOS 同步防覆盖、日期同步修复和若干 iOS UI/交互修复；Android 当前先复用现有 LAN 协议，不改桌面端接口。

## 当前目标

当前阶段目标是维护 macOS + iOS 局域网同步链路，搭建 Android 原生端同步基础能力，并继续让 AI / Codex 后续接手时优先读取短上下文文件，而不是反复加载完整历史流水账。

## 当前已完成

- macOS 主应用使用 SwiftUI + SQLite，本地优先，支持任务排期、模块、状态、优先级、卡片颜色、便签、回收站和备份。
- macOS 1.4.1 包版本已写入 `package.json`、`native-mac/Seqra/AppBrand.swift` 和 Xcode `MARKETING_VERSION`。
- LAN sync server 已进入 macOS app 打包流程，打包时嵌入 `server/`、`node_modules` 和单文件 Node，并排除 `server/data`。
- 同步服务健康检查使用 `syncGuardVersion = ios-desktop-field-guard-2026-06-30b` 防止旧 Node 服务误接管同步。
- iOS 已有 SwiftUI/SwiftData 项目，当前形态包含 `看板`、`待办`、`设置` 三栏底部导航。
- iOS 已完成配对、拉取、推送、删除 tombstone、回收站恢复、任务详情、任务编辑器、最小冲突处理入口和部分设置子页。
- iOS 删除推送已做一次真机服务端验收：测试任务 `3B1B0EC1-4B03-4664-B0C7-7B2EC98E1838` 从 iPhone 删除并推送后，Mac server/SQLite 写入 `deleted_at=2026-07-01T09:45:11Z`，`sync_events` 记录 iPhone device delete。
- iOS 通知设置已接入系统通知授权、截止日期提醒调度和关闭开关取消待排通知；已构建、安装、启动并通过手机端手动验收，版本 `1.4.1`。
- iOS 同步冲突处理已加入电脑端快照保存、字段差异对比、单条处理、批量处理，以及保留手机版本后自动推送到电脑；关于我们页已改为真实应用图标、工具能力描述和版本号显示。已构建、安装并启动到 iPhone `卤鸡爪`，版本 `1.4.1`。
- iOS 已修复冲突后任务在手机端看起来消失的问题：复现路径是先从电脑拉取，随后双端修改同一任务，再从手机推送；根因是 `pulledVisibleTasks` 的旧桌面快照在展示合并时覆盖了本地 SwiftData 冲突任务。现在本地任务优先覆盖拉取缓存，且 push rejected/version_conflict 后会移除对应 pulled cache。已构建、安装并启动到 iPhone `卤鸡爪`，版本 `1.4.1`。
- iOS 已修复手机编辑后推送显示“没有待推送更新”的问题：根因是编辑入口可能拿到 pulled cache 里的任务对象，保存时只改了内存缓存，没有把 SwiftData 持久任务标记为 `pendingUpdate`。现在普通编辑保存和详情页“完成任务”都会先按 id 找本地持久任务，必要时复制入库，再进入待推送。已构建、安装并启动到 iPhone `卤鸡爪`，版本 `1.4.1`。
- iOS 针对“编辑后仍提示没有待推送更新”继续加固：新增 `PendingUpdateQueue`，保存、创建、恢复、完成会写入待推送快照，push 时合并 SwiftData、本地删除队列和本地更新队列。已完成 generic iOS build、签名 generic iPhoneOS build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 已修复 push 显示“0 项成功，1 项冲突”但同步冲突入口为空的问题：若 rejected 冲突来自 `PendingUpdateQueue`，会先把对应快照写回 SwiftData，再由 `applyPushResult` 标记为 `conflict` 和保存电脑端快照。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 继续加固同步冲突入口：新增 `PendingConflictQueue`，入口数据源合并 SwiftData conflict 和 pending conflict snapshots；rejected 判断放宽到 `reason/status` 为 conflict/version_conflict 或带 client/server version。已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 同步冲突现已支持设置页自动预检：进入设置页会拉取电脑端任务，和本机待推送变更做版本/内容比对，提前标记同步冲突；已有冲突缺少电脑端快照时会自动回填对比数据。冲突处理按钮文案统一为“保留电脑版本 / 保留手机版本”。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 同步冲突差异对比继续加固：若先点推送触发 version conflict，push 后会尝试重新拉取电脑端任务补齐电脑快照；打开同步冲突页时也会再次补齐缺失快照。离线编辑先进入本地待推送队列，联网后再补快照或推送，不会因为离线时拉不到电脑快照而丢待推送。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 已修复杀掉后台再打开后看板/待办为空、进入设置页后才恢复的问题：上次拉取/预检得到的任务会写入本地展示缓存，启动时先恢复缓存；旧版本首次升级后若缓存为空且已配对，会静默从电脑端拉取一次填充首屏。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 任务详情页与编辑页分工已收口：任务卡点击进入详情页，用于查看完整信息和快速推进状态；完整字段修改仍通过“编辑完整信息”进入编辑页。详情页快速状态更新会写入 SwiftData、`PendingUpdateQueue` 和展示缓存，等待下一次推送到电脑。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 任务详情页进一步改为“状态 + 便签”快速草稿：四个状态按钮只负责选择具体任务状态，便签可直接编辑，底部按钮统一为“应用调整”；完整字段仍通过“编辑完整信息”进入编辑页。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 任务卡元信息密度已微调：看板/待办任务卡日期展示改为 `yy-M-d`，例如 `26-7-12`；元信息图标和文字间距收紧。该改动只影响任务卡 UI 展示，不改变同步、存储或编辑器日期格式。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 列表-详情-状态更新链路已完成手机端验收：看板/待办任务卡、详情页状态与便签快速应用、返回列表刷新、任务卡紧凑元信息均确认一致，无需新增待办页规则。
- iOS 动效与交互体验第一轮已完成代码接入、iPhone signed build、`devicectl` 安装和启动：顶部看板周期按钮与待办筛选按钮统一为滑块选中态；底栏收起/展开改为当前 tab 图标共享元素向右侧圆形按钮收纳/回位，文字渐隐；任务卡、详情页、列表变化与设置同步按钮增加轻量动效/触感。
- iOS 动效细节已按 Liquid Glass/产品 UI 的减法方向继续收口：普通点击底栏切换时只保留选中滑块移动，图标和文字不再做跳动/缩放；顶部看板周期和待办筛选选中态已从 matched geometry 改为直接计算位置的胶囊滑块；底栏收起不再整体缩放，只做轻量右移淡出并保留当前 tab 图标连续性。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`，等待手机端体验确认。
- iOS 顶栏/底栏滑块已进一步对齐 macOS 端 `SlidingSelectionBackground`：动画曲线使用 macOS `SeqraMotion.selection` 对应的 `.easeOut(duration: 0.16)`，滑块按 `selectedIndex` 而不是 enum/object 触发动画，分段宽度与 inset 计算方式也贴近 macOS。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 设置二级页面已隐藏主底栏：从设置进入同步冲突、回收站、通知设置、关于我们时，底栏会退出并释放底部空间；返回设置首页后恢复底栏。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS 暗色模式已完成重绘：不沿用 macOS 过深底色，改用雾灰暗色背景；原蓝色主按钮/滑块在暗色模式下同步为 macOS 暗色主题青色；设置、看板、待办、任务详情、任务编辑、底栏、任务卡和弹出菜单已接入 adaptive surface/text token，减少未适配浅色块和低对比文字。已完成 iPhone signed build、`devicectl` 安装和启动，版本 `1.4.1`。
- iOS Xcode target `MARKETING_VERSION` 已跟随产品版本统一到 `1.4.1`。
- iOS 到 desktop 同步已防止手机端覆盖桌面专属 `note_color` / `sort_order`。
- planner 日期字段 `start_date` / `due_date` 已按 `yyyy-MM-dd` 解析和发送，避免同步后漂移到当前日期；时间戳仍使用 ISO。
- iOS board/todo 排序已加入稳定 fallback，减少滚动或刷新时同排序键任务跳动。
- iOS UI 已按 flatglass/liquid 风格做过多轮收敛，包括底栏、任务卡、排序/筛选 popover、设置行、任务编辑控件和暗色模式。
- Android 原生项目已新增到 `android/`，是独立 Gradle 工程，采用 Kotlin + Jetpack Compose + Material 3 + ViewModel/StateFlow + Coroutines + OkHttp + DataStore；没有尝试自动转换 Swift 代码。
- Android 第一阶段已实现手动输入/保存电脑端 IP 和端口、测试 `/health`、从 `/api/v1/tasks?includeDeleted=1` 拉取任务、把本机待推送任务 POST 到 `/api/v1/sync/push`、显示同步成功/失败状态。设置页已包含已配对电脑、配对电脑、拉取任务、推送到电脑、同步冲突、回收站、外观设置入口。
- Android 真实同步闭环已收口到基础可验证状态：配对弹窗可输入 IP/端口并写入 DataStore，设置页展示真实 `IP:端口`；连接检测使用 `/health`；拉取成功会写入 `TaskRepository.tasks` 的共享 StateFlow，看板页和待办页自动刷新真实任务；推送会通过现有 LAN API 发送当前待推送任务并展示成功/失败反馈。mock 任务仅作为未连接或未拉取前的 fallback。
- Android 已新增任务详情页基础闭环：看板/待办任务卡可点击进入详情，详情展示完整任务字段；状态和便签可本地编辑，进度由状态表达，保存后更新共享任务 StateFlow 并标记待推送。设置页 Snackbar 已改为显示后消费，切换回设置页不会重复播放旧的拉取成功提示。
- Android 第二阶段已加入最近任务缓存和真机验收文档：任务列表使用 DataStore + JSON 快照缓存，启动时优先恢复缓存，没有缓存或缓存解析失败才回到 mock；本地创建/编辑、拉取成功、推送结果都会更新缓存。设置页“推送到电脑”显示本地待推送数量，待推送状态可随缓存保留到重启后。
- Android 构建环境已安装为用户级共享环境：JDK 17 位于 `~/.local/share/jdks/temurin-17`，Android SDK 位于 `~/Library/Android/sdk`，Gradle 8.9 位于 `~/.local/opt/gradle-8.9` 并通过 `~/.local/bin/gradle` 暴露；环境变量已写入 `~/.zshrc` 和 `~/.zprofile`。
- Android 已完成 `gradle assembleDebug` 构建验证，产物为 `android/app/build/outputs/apk/debug/app-debug.apk`。
- Android 产品壳子已拆出轻量结构：`data/model` 放 `SeqraTask` / `TaskStatus` / `TaskPriority`，`data/local` 放 DataStore，`data/remote` 放 `SeqraApiClient`，`data/repository` 放 `TaskRepository` / `PairingRepository`，UI 拆为 `board`、`todo`、`settings`、`components`、`navigation`。
- Android 当前三栏底部导航固定为看板、待办、设置；返回键在非看板 tab 回到看板，不在三个主 tab 之间堆返回栈。看板页已有周期切换和任务卡片，待办页已有筛选和截止日期分组，设置页已有同步入口和基础反馈。
- 根目录旧长 `handoff.md` 与 `CHANGELOG.md` 已原样归档到 `docs/archive/`。
- 新增 AI 专用入口文档位于 `docs/ai/`，后续新会话应优先读取这些短文档。

## 当前未完成

- iOS 与根仓库的 Git 关系待确认：`ios/Seqra-iOS` 当前是嵌套独立仓库，根仓库不跟踪 `ios/` 源码；未来需决定保持独立、改 submodule，还是合并进根仓库。
- iOS 冲突处理、保留手机后自动推送、冲突后任务继续可见、关于我们优化、编辑待推送队列加固、rejected 冲突入口显示、pending conflict 独立兜底队列、设置页自动预检冲突、缺快照自动补齐、push 后/冲突页补齐电脑端快照、杀后台启动恢复、详情页状态+便签快速应用，以及任务卡紧凑元信息已完成代码接入、构建、真机安装、启动和手机端验收。
- iOS 删除同步曾定位到 tombstone upload 路径，当前已有多轮加固，且真机服务端/SQLite 验收已通过；仍建议补 Mac UI 自动刷新、回收站显示和 iOS 再拉取界面确认。
- Android 构建环境已通过；本轮产品壳子完成后仍需执行 `gradle assembleDebug` 验证。若 Codex 自动审批额度拦住构建，需要用户稍后批准/重试。
- Android 当前任务列表为 StateFlow + DataStore JSON 快照：启动时先恢复最近任务缓存，真实拉取成功后被远端任务覆盖，详情页本地编辑也写回同一 StateFlow 和缓存；配对电脑信息同样持久化在 DataStore，当前只支持手动输入 IP / 端口配对，扫码/自动发现尚未实装；暂未接 Room。下一阶段重点是真机 LAN 验收、扫码/自动发现配对、冲突详情、回收站详情和 flatglass/liquid 视觉精修。
- macOS 设置页登录项开关曾有 `SMAppService.status()` 相关崩溃风险，目前以 UserDefaults 兜底，register/unregister 真机行为仍建议复测。
- macOS Task Canvas 曾有 SwiftUI `ScrollEnvironmentStorage` 崩溃记录，是否已完全规避待确认。
- `README.md` 已更新到当前 `1.4.1` 和 LAN sync 状态。

## 关键技术决策

- macOS 主数据源使用本地 SQLite，UI 以本地数据库为主要 source of truth。
- 产品保持本地优先；局域网同步是本机/手机之间的 LAN 能力，不是云同步。
- macOS 同步服务通过本地 Node LAN server 暴露 pairing、tasks、sync、health 等接口。
- planner 日期字段必须按日期字符串 `yyyy-MM-dd` 处理，不应把 `start_date` / `due_date` 当 ISO timestamp。
- iOS 任务卡可用 `yy-M-d` 作为紧凑展示格式；这不是同步或存储格式，编辑器和 API 仍保持 `yyyy-MM-dd`。
- iOS 正常任务 push 不应覆盖 desktop-only 字段：卡片颜色 `note_color` 和手动排序 `sort_order`。
- 删除采用 soft delete / tombstone，同步后桌面进入回收站，而不是直接硬删除。
- iOS 当前产品结构采用 `看板` / `待办` / `设置` 三栏底部导航。
- Android 当前产品结构也采用 `看板` / `待办` / `设置` 三栏底部导航，技术实现必须保持原生 Kotlin + Jetpack Compose，不做 Swift 自动转换。
- UI 方向保持 restrained flat glass / liquid glass：轻、平、原生感，避免重玻璃拟物和营销页式装饰。
- iOS 版本跟随产品版本，当前与 macOS/package 统一为 `1.4.1`。
- iOS 冲突处理保存电脑端快照用于字段级对比；设置页会自动预检本机待推送变更与电脑端当前任务的差异；处理动作支持单条和批量，保留电脑版本会拉取并应用桌面端内容，保留手机版本会转为待推送更新并自动推送到电脑。
- iOS 任务详情页定位为查看和快速动作，支持快速改状态和便签；编辑页定位为完整字段修改；详情页不要重复塞完整表单。
- iOS 设置二级页面定位为局部任务页，不保留三栏主底栏。
- Windows Tauri 版本存在，但当前阶段主上下文聚焦 macOS + iOS + LAN sync；Windows 细节需要时再读对应目录。
- iOS 子项目的 Git 归属待确认，后续 Codex 检查变更必须同时检查根仓库和 `ios/Seqra-iOS` 子仓库。

## 下一步建议

1. 先决定 `ios/Seqra-iOS` 的 Git 归属：继续独立仓库、改 submodule，或合并进根仓库。
2. 按 `docs/android-lan-sync-test.md` 用可访问 Mac LAN IP 的 Android 设备验证已安装的 `安装包/Seqra-1.4.1-android-debug.apk`：手动输入 IP/端口保存地址、测试连接、拉取任务后看板/待办刷新、进入详情页编辑状态/便签、重启后确认缓存仍展示任务、再从设置页推送到电脑。
3. Android 下一阶段补扫码/自动发现配对、冲突详情页、回收站详情页、本地任务缓存策略和 flatglass/liquid 视觉 polish；Room 可在真实同步流程稳定后接入。
4. 补 Mac UI 自动刷新、回收站显示，以及 iOS 再拉取后任务不复活的界面层验收。
5. 在 iPhone 上体验暗色模式：重点看雾灰背景、青色强调按钮/滑块、设置/看板/待办/详情/编辑页的可视性和美观性。
6. 在 iPhone 上验证进入设置页即可自动显示同步冲突，且同步冲突页字段差异、批量处理、保留手机版本后自动推送、真实图标和版本号显示正常。
7. 复测“先从电脑拉取、手机修改并保存、电脑也修改同一任务、进入手机设置页”的路径，确认不点击推送也能进入同步冲突。
8. 对 macOS 设置页登录项开关做一次实机 register/unregister 验证。

## 历史归档

- `docs/archive/handoff-2026-07-01-before-ai-docs-restructure.md`：本次重构前完整 `handoff.md`，包含 macOS/iOS 同步、打包、UI、Task Canvas 等长历史。
- `docs/archive/changelog-2026-07-01-before-ai-docs-restructure.md`：本次重构前完整 `CHANGELOG.md`，包含历史版本和阶段性变更流水。
