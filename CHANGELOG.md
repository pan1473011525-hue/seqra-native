# Changelog

## Seqra macOS 2.7.2 — 2026-09-12

- 将子任务双击编辑和拖拽的命中区域限定到文字/日期区域，避免勾选按钮等待整行手势判断。
- 保留原有事务保存与失败回滚机制，验证连续完成/取消及撤销重做。

## Seqra macOS 2.7.1 — 2026-09-12

- 专项侧栏采用与任务详情一致的标题、内容分区和细分隔线。
- 主要操作固定在底部独立区域；复制、分类查看收纳在对应分区标题旁。
- 分区随可用高度适度分布，长内容继续滚动，底部操作不遮挡正文。

## Seqra macOS 2.7.0 — 2026-09-12

- 右侧栏按今日、周期、任务、数据分别显示收尾事项、截止安排、待整理任务和总结记录。
- 截止日期与跨期未完成项可直接筛选周期主界面，并遵循当前状态筛选；切换周期自动清除日期筛选。
- 新增待安排、长期未更新、待确认完成筛选，关闭任务详情后保留筛选。
- 总结历史共享实时数据；侧栏支持打开对应周期/版本和复制，查看不调用 API。

## Seqra macOS 2.6.2 — 2026-09-11

- 右侧任务详情将跟随方式/状态选项与确认完成按钮改为左右排列。
- 侧栏完成入口（包括状态菜单）遇到未完成子任务时提示剩余数量；取消保留状态，确认仅完成主任务。

## Seqra macOS 2.6.1 — 2026-09-11

- 总结工具栏合并为一排，默认标准篇幅；模型设置收纳到设置页，未配置时由生成入口打开配置。
- 恢复可读的本地工作摘要，移除来源展开与底部技术提示；正文随内容完整展开，支持编辑、自动保存和撤销重做。
- 新增可搜索、按周/月/季度筛选的历史总结；每次生成保留独立版本，自动迁移旧草稿，查看历史不调用 API。

## Seqra macOS 2.6.0 — 2026-09-11

- 新增 DeepSeek / OpenAI Chat Completions 兼容接口配置、钥匙串密钥保存和连接测试。
- 周、月、季度汇报改为基于工作事实的 API 总结，支持精简/标准、编辑、复制、来源查看和本机事实摘要。
- 新增任务状态/备注变化历史，避免把仅修改备注当作再次完成；旧记录保留时间不确定性。
- 增加来源引用校验、长记录分批、失败保留原稿和取消；总结编辑与其他输入框使用原生文字撤销。

## Seqra macOS 2.5.0 — 2026-09-11

- 构建 252：修复备注输入中与保存后撤销/重做快捷键失效，原生菜单实时校验，新增真实主窗口键盘与菜单验收。

- 添加子任务或更新备注后自动进入规划中；开始或完成子任务后自动进入推进中。最终完成仍需手动确认。
- 新增状态菜单、持久手动覆盖、恢复跟随进度、无子任务时开始推进和全部子任务完成提示。
- 备注支持双击原位编辑，字号与布局保持一致；编辑态仅显示随主题变化的极淡底色，无编辑、保存、取消按钮或快捷键提示。点击外部或切换任务保存，支持现有撤销重做快捷键；失败保留会话草稿。
- 父子任务联动使用同一 SQLite 事务与撤销记录；备注只修改最新任务的备注字段。

## Seqra 2.4.0 — 2026-08-31

### Security

- 桌面本机 API 与局域网 API 分离：本机使用实例令牌，移动端使用 HTTPS 与证书固定。
- 配对码只能由 Mac 本机授权生成，改用加密安全随机数，并增加按配对码与来源地址的尝试限制。
- 已配对设备请求增加持久 nonce 去重，同一签名请求无法在有效窗口内重复执行。
- CORS 从通配符改为受信任本地来源允许列表；bootstrap 与业务接口不再匿名暴露给局域网。

### Changed

- iOS 普通同步改为保留本地待上传修改的合并流程；冲突进入显式冲突队列。
- “用电脑数据覆盖手机”迁入高级同步，执行前创建 SwiftData 与同步队列安全快照。
- 同步主文案统一为“同步 / 待上传 / 冲突 / 高级覆盖”，并显示上次成功同步时间。
- macOS 主窗口最小尺寸调整为 860×620；窄窗口自动收起右侧上下文栏并压缩侧栏。
- 两端主题文字和语义状态色改为满足 WCAG AA 的实心派生色。
- iOS 字体角色改用 Dynamic Type text styles，任务卡改为内容驱动最小高度，底部导航保持稳定可见。
- iOS 页面标题加入宋体候选链与 serif 兜底；正文、卡片和元信息改用受控缩放字号，整体密度与留白重新收口。
- iOS 任务元信息改为宽度自适应的一行/两行布局；底栏与主内容建立独立布局边界，“我的”页同步缩减图标底板和列表间距。
- iOS 控件设计语言与 macOS 统一：卡片保持 12pt，按钮/字段统一 8pt，分段选择器选中块统一 6pt；主、次、危险和设置行操作使用同一套填充、描边与按压反馈。
- iOS 底栏、任务筛选、周期/数据范围、空间视图切换均改为 macOS 式圆角矩形选择态；圆形只保留复选框、状态点和数据图形。
- 同步协议固定为 v5，并公开最小/最大版本与 capability 协商信息。

### Fixed

- 修复 iOS 下拉刷新会全量删除本地任务并清空待同步队列的数据丢失风险。
- 修复同网段设备可自行生成配对码完成授权的问题。
- 修复已签名同步请求可在五分钟内重放的问题。
- 修复 macOS 停止同步服务时会终止所有占用 3100 端口进程的问题。
- 修复 iOS 数据迁移失败直接崩溃的问题；现在进入可导出诊断、重试或隔离存储的恢复界面。
- 补齐自定义滑动操作、标签栏和图标按钮的 VoiceOver 操作与选中语义。
- 重构 macOS 右侧任务详情操作区：编辑与回收站按钮脱离滚动文档，固定悬浮于面板底部，使用 288×32pt 恒定操作条、139pt 等宽按钮、10pt 间距和左右各 16pt 安全边距；只有实际内容越过按钮顶边时才将整条透明度降至 78%，悬停或内容滚出遮挡区后恢复 100%，不再用内容总高度误判，也不改变尺寸、位置或圆角。滚动末尾保留 48pt 安全区，使最后一行完整停在按钮上方。修复滚动条出现时按钮偏移及回收站按钮右缘裁切，并为“编辑任务”补充 Lucide `pencil-line` 图标。
- 修复 iOS 中文字体回退导致标题宋体未生效、正文黑体异常放大，以及任务状态被固定槽宽过早截断的问题。
- 修复 iOS 长内容可绘制到底部导航背后的布局问题。
- 修复 iOS 26 二级页默认圆形 Liquid Glass 返回按钮与应用控件不一致的问题；数据、回收站、冲突、通知、关于和高级同步页改用应用自有 8pt 返回控件。

### Performance

- 同步删除、更新、冲突、空间和每日安排队列增加进程内缓存，避免 SwiftUI 重绘时反复解码 UserDefaults 或文件。

## Seqra 2.3.1 — 2026-08-28

### Fixed

- 修复 macOS 主窗口关闭后点击 Dock 图标会同时恢复旧窗口并创建新窗口的问题；现在仅恢复原主窗口。

## Seqra 2.3.0 — 2026-08-24

### Changed

- 完成 macOS 原生端“现代东方日课 + 现有三栏结构”正式界面升级，统一主题、字体、间距、按钮、输入框、开关和分类切换组件。
- 空间列表、今日、任务、周期、数据、设置与回收站完成视觉和交互收口；空间画布仅适配主题颜色与按钮外观，冻结结构保持不变。
- 设置页手机同步与数据备份操作改为和对应说明同行；备份数量、数据目录、备份目录和立即备份按单一操作序列右对齐。

### Fixed

- 修复数据页生成周期汇报后中栏宽度变化的问题，标准窗口和最小窗口下操作前后均保持固定几何。
- 保持工作文件夹为本机独占数据，今日重点继续按日期隔离并参与既有 LAN 同步。

## Seqra 2.0.1 — 2026-07-20

### Changed

- macOS 今日重点卡统一固定为 108pt 高；标题与备注在空间不足时从末尾折叠，不再随内容改变卡片节奏。
- macOS 周期、数据和今日的日期导航统一为“前一项 / 居中日期 / 后一项”；居中文本可点击返回当前日期或当前周期，并在当前状态使用主题强调色。
- macOS 甘特条改为只表达状态与时间范围，任务名称仅保留在左侧任务列。
- macOS 空间画布新增 60%–160% 缩放控制、触控板捏合缩放及中键拖动平移。
- macOS 滚动视图统一隐藏持久滚动轨道，降低视觉重量。

## 当前开发阶段 / 当前版本

当前阶段：Seqra 1.4.1 macOS + iOS LAN sync / Android 原生端第一阶段

### Added

- 新增 AI 专用上下文入口目录 `docs/ai/`。
- 新增 `docs/ai/CURRENT_STATE.md`，用于新 Codex 会话快速了解当前项目状态。
- 新增 `docs/ai/NEXT_ACTIONS.md`，用于记录下一步可直接执行的任务。
- 新增 `docs/ai/DECISIONS.md`，用于记录关键产品和技术决策。
- 新增 `docs/ai/KNOWN_ISSUES.md`，用于记录当前仍有意义的问题和风险。
- 新增 `docs/ai/CONTEXT_INDEX.md`，用于索引当前入口文件和历史归档。
- iOS 设置页新增“同步冲突”入口，显示冲突数量，并提供单条“用电脑版本”或“保留手机”处理动作。
- iOS 通知设置接入系统通知授权、截止日期提醒调度，以及关闭开关时取消已排截止提醒。
- iOS 同步冲突处理页加入电脑端快照保存、字段差异对比，以及单条/批量“用电脑版本”或“保留手机”处理。
- iOS 冲突处理选择“保留手机”后会自动推送本机版本到电脑，成功、失败和仍冲突状态会回写到设置页同步提示。
- iOS 设置页新增同步冲突自动预检：进入设置页会拉取电脑端任务并提前标记本机待推送变更中的冲突。
- iOS 新增本地展示缓存，用于恢复上次拉取/预检后的任务列表，避免杀后台重开后看板/待办空白。
- iOS 任务详情页新增快速推进状态，支持在详情页切换待开始、规划中、推进中和已完成。
- iOS 任务详情页新增便签快速编辑，状态和便签统一通过“应用调整”写入本地待推送。
- iOS 任务卡新增紧凑元信息展示：日期显示为 `yy-M-d`，图标与文字间距收紧，以减少多人参与人时的折叠。
- iOS 列表-详情-状态更新链路完成验收收口：看板/待办任务卡、详情页状态与便签快速应用、返回列表刷新和任务卡信息密度保持一致。
- iOS 动效与交互体验第一轮：看板周期按钮和待办筛选按钮统一为滑块选中态；底栏收起/展开改为当前 tab 图标向右侧圆形按钮收纳/回位；任务卡增加按压反馈，详情页“应用调整”增加成功反馈，列表变化和设置同步按钮增加轻量动效/触感。
- iOS 动效细节继续按减法收口：底栏普通切换只保留选中背景滑动，图标和文字不再跳动；看板周期和待办筛选按钮的选中态从 matched geometry 改为直接位置计算的胶囊滑块；底栏收起减少整体缩放，只保留轻量右移淡出和当前 tab 图标连续性。
- iOS 顶栏/底栏滑块动画继续对齐 macOS 端实现：使用 `.easeOut(duration: 0.16)`，并改为按 `selectedIndex` 驱动滑块动画，减少 enum/object 状态变化带来的不稳定触发。
- iOS 设置二级页面隐藏主底栏：同步冲突、回收站、通知设置、关于我们进入后释放底部空间，返回设置首页后恢复三栏底部导航。
- iOS 关于我们页改为显示真实应用图标、工具能力描述和当前版本号。
- iOS 暗色模式重绘：新增雾灰暗色背景、adaptive surface/text token，并将暗色模式下原蓝色主按钮和滑块同步为 macOS 暗色主题青色。
- 新增 Android 原生项目骨架 `android/`，采用 Kotlin + Jetpack Compose + Material 3 + ViewModel/StateFlow + Coroutines + OkHttp + DataStore。
- Android 第一阶段已接入现有 LAN sync 协议：保存电脑端地址、测试 `/health`、拉取 `/api/v1/tasks?includeDeleted=1`、推送 `/api/v1/sync/push`，并显示成功/失败状态。
- Android 设置页已包含“已配对电脑 / 配对电脑 / 拉取任务 / 推送到电脑 / 同步冲突 / 回收站 / 外观设置”入口；看板和待办先消费同步任务列表。
- 新增 `scripts/install-android-build-env.sh`，用于安装用户级 Android 构建环境：Temurin JDK 17、Android SDK command-line tools、platform/build-tools、Gradle，并写入 `~/.zshrc` / `~/.zprofile` 供其他项目复用。
- Android 产品壳子拆出轻量结构：`data/model`、`data/local`、`data/remote`、`data/repository`、`navigation`、`ui/board`、`ui/todo`、`ui/settings`、`ui/components`。
- Android 看板页补齐任务看板标题、日期范围、搜索/排序/新增入口、周/月/季度/全览分段、周期任务区域和任务卡片列表。
- Android 待办页补齐全部/推进中/已完成筛选，以及今天截止、明天截止、本周稍后等按截止日期分组的任务列表。
- Android 设置页补齐已配对电脑卡片、连接状态、拉取任务、推送到电脑、配对电脑、同步冲突、回收站和外观设置入口；操作反馈通过状态文本与 Snackbar 展示。
- Android theme 扩展 `SeqraColors`、`SeqraSpacing`、`SeqraRadius`、`SeqraTypography`，浅色优先并保留暗色模式基础适配。
- Android 配对电脑流程升级为真实可用：点击“配对电脑”可输入 IP/端口、测试连接、保存到 DataStore；设置页会显示已保存的真实 `IP:端口` 和连接状态。
- Android 拉取任务已写入共享 `TaskRepository.tasks` StateFlow，看板页和待办页不再各自维护独立 mock 列表；真实拉取成功后两页自动展示电脑端任务。
- Android 推送任务已通过现有 LAN API `/api/v1/sync/push` 发送当前待推送任务，并在设置页展示成功、冲突/失败数量和短错误提示。
- Android 新增任务详情页：看板和待办任务卡可点击进入详情，详情页展示任务名称、模块、负责人、开始/截止日期、状态、优先级、进度表达和便签。
- Android 任务详情页支持轻量本地编辑状态和便签；进度由状态表达，内部 `progress` 仅作为接口兼容字段随状态映射生成。保存后更新统一 `TaskRepository.tasks` StateFlow 并标记为待推送；推送仍由设置页手动触发。
- Android 新增 DataStore + JSON 最近任务缓存：拉取成功、本地创建/编辑、推送结果都会写入快照；App 启动优先恢复缓存，缓存缺失或解析失败时再回到 mock fallback。
- 新增 `docs/android-lan-sync-test.md`，记录 Android 真机 LAN 同步验收路径、Mac 服务启动、IP 获取、拉取/编辑/推送验证和常见失败原因。

### Changed

- `handoff.md` 改为当前可接手状态，不再承载完整历史流水账。
- `CHANGELOG.md` 改为只保留当前阶段和最近有用变化。
- 历史交接与变更记录转移到 `docs/archive/`，后续需要追溯时再读取。
- 当前文档明确记录 `ios/Seqra-iOS` 是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码。
- iOS Xcode target `MARKETING_VERSION` 已从 `1.0` 统一到当前产品版本 `1.4.1`。

### Fixed

- 降低后续 AI / Codex 接手项目时必须加载的默认上下文体量。
- 避免 `handoff.md` 和 `CHANGELOG.md` 继续无限增长。
- 补齐 iOS version conflict 的最小人工出口，避免冲突只表现为推送结果文本。
- 修复 iOS 从电脑拉取后，双端修改同一任务再由手机推送产生冲突时，任务在手机列表中看起来消失的问题；本地 SwiftData 任务现在优先覆盖 pulled cache，push rejected/version_conflict 后会移除对应 pulled cache 条目。
- 修复 iOS 编辑拉取后的任务再推送时显示“没有待推送更新”的问题；编辑保存和详情完成动作现在都会先解析到 SwiftData 持久任务，再标记 `pendingUpdate`。
- 加固 iOS 编辑待推送检测：新增 `PendingUpdateQueue`，保存、创建、恢复和完成任务会记录本地待更新快照，push payload 会合并 SwiftData、本地删除队列和本地更新队列。
- 修复 iOS push 返回版本冲突但设置页“同步冲突”入口为空的问题；rejected 的待更新快照现在会先写回 SwiftData，再标记为 `conflict`。
- 加固 iOS 同步冲突入口：新增 `PendingConflictQueue`，入口合并 SwiftData conflict 与本地冲突快照；rejected 冲突识别不再只依赖 `reason == version_conflict`。
- 修复 iOS 同步冲突差异对比缺电脑端快照时只能提示重新推送的问题；设置页自动预检会回填电脑端快照，冲突选择文案统一为“保留电脑版本 / 保留手机版本”。
- 修复 iOS 先推送触发冲突后差异对比仍可能缺电脑端快照的问题；push 冲突后会尝试重新拉取电脑端任务补齐快照，打开冲突页也会再次补齐。
- 修复 iOS 杀后台再打开后看板/待办为空、进入设置页后才恢复的问题；启动时会恢复本地展示缓存，首次升级缓存为空且已配对时会静默拉取电脑端任务填充首屏。
- 收口 iOS 任务详情页与编辑页分工：详情页用于查看、快速改状态和便签更新，完整字段修改统一进入“编辑完整信息”；底部动作改为“应用调整”。
- 调整 iOS 看板/待办任务卡日期和元信息行密度；该改动只影响 UI 展示，不改变同步、存储或编辑器日期格式。
- 修复 iOS 暗色模式可视性差的问题：设置页、看板、待办、任务详情页、任务编辑页、底栏、分段控件、弹出菜单和任务卡已清理固定浅色材质或低对比暗色文本。
- 验证 iOS 真机删除推送能写入 Mac server/SQLite tombstone：测试任务 `3B1B0EC1-4B03-4664-B0C7-7B2EC98E1838` 删除后写入 `deleted_at=2026-07-01T09:45:11Z`，并产生 iPhone delete sync event。
- iOS 通知设置实装版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 通知设置已通过手机端手动验收。
- 修复 Android 设置页 Snackbar 重复播放旧提示的问题；设置页显示 Snackbar 后会消费 `feedbackMessage`，从看板/待办切回设置不会重新弹出上一次“已从电脑拉取 xx 项任务”。
- Android 设置页“推送到电脑”会显示本地待推送数量；本地编辑后的 `pending_update` 状态会随任务快照缓存保留，推送成功后清除，推送失败时保留。

### Removed

- 根目录 `handoff.md` 与 `CHANGELOG.md` 不再保留完整历史版本流水。
- 未删除历史内容；旧内容已原样归档。

### Notes

- 根仓库当前分支为 `feature/ios-desktop-sync`。
- macOS/package/iOS 当前版本统一为 `1.4.1`。
- iOS 子项目仍是嵌套独立 Git 仓库，后续提交需分别处理根仓库与 `ios/Seqra-iOS`。
- `README.md` 已更新到当前版本和 LAN sync 状态。
- Android 骨架当前未做 Swift 自动转换，不改 macOS 服务端接口；已完成 `gradle assembleDebug` 验证，并产出 `android/app/build/outputs/apk/debug/app-debug.apk` 和 `安装包/Seqra-1.4.1-android-debug.apk`。2026-07-03 13:27 缓存增强构建版已通过 `adb install -r` 安装到设备 `AQMFQCNV7TEIG6PR`。
- iOS 冲突处理和关于我们优化版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突自动推送闭环版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突可见性修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 编辑待推送修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 待更新队列加固版本已完成 generic iOS build、签名 generic iPhoneOS build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS rejected 冲突入口显示修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS pending conflict 独立兜底队列版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突自动预检和缺快照回填版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 杀后台启动恢复修复版已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 详情页快速推进版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突差异快照补齐和详情页便签快速编辑版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 任务卡紧凑元信息版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 底栏/顶部滑块动效减法修正版已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 对齐 macOS 滑块动画版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 设置二级页隐藏底栏版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 暗色模式重绘版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。

## 历史版本

- `docs/archive/handoff-2026-07-01-before-ai-docs-restructure.md`：重构前完整交接文档。
- `docs/archive/changelog-2026-07-01-before-ai-docs-restructure.md`：重构前完整变更日志。
