# E3 / E4 / E5 / E8 续作记录

2026-10-13；分支 `codex/mac-native-audit-debt`。基线 `e93292c`，本轮不合并、不推送、不发布；版本仍为 2.8.1 / 285。未执行打包脚本，未改签名、公证、内嵌 Node 或其他平台代码。本文补充 `AuditDebtReport.md` 的旧状态；旧失败实验保留，不把它们改写为成功。

证据目录 `/tmp/seqra-native-audit-p2`。所有性能对比使用同一确定性数据集、相同 Debug 插桩；数字是本机单次测量，不能当作帧率或真实用户工作区的保证。真实窗口、原生事件自动化和人工视觉检查分别列出，不能代替真人 VoiceOver 或 iPhone 验证。

## 逐项交付

[E3] 完成 | SpacePage.swift；Manual/SpaceCanvasPerformanceValidation.swift；verify-mac-space-performance.sh；instrument-mac-space-performance.py | `bash scripts/verify-mac-space-performance.sh`；基线副本同命令加 `--baseline` | 600任务、30次相同平移：SpacePage body 30→0，布局计算30→0，分支查询1080→0，卡片body18000→0；循环3930.758→1284.105ms；`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | 循环含固定等待，只以计数衡量派生工作；不宣称FPS；解锁后真实滚轮累计位移、中键平移、小地图导航均PASS，见下方补验。相机独立子视图，缩放仍重新排版；207行对等迁移为相机提取的必要挪移，没有批量格式化。

[E4] 完成 | SpacePage.swift；Manual/NativeCanvasInputValidation.swift；Manual/NativeEventRelay.swift | `bash scripts/verify-mac-space-performance.sh --virtualized`；`bash scripts/verify-mac-space-performance.sh --native-input`；三版同fixture逐卡frame比较 | 对比E3后同600任务：挂载重卡600→96（初始）、600→113（30次平移后）；列表首屏行body1200→28；平移world frame读取0→0；`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | 无限offset画布采用等尺寸占位和可视区裁剪；列表用LazyVStack。首轮及失效时必须测齐，轻量slot仍保留600个，不是整体O(可见项)。代价见下表，不能称所有操作更快；解锁后完整原生输入入口PASS，含离屏拖放落库、源卡保活、列表滑块显隐及PageDown/PageUp焦点保持。End在新旧实现都不响应，Home及全列表末行键盘可达未验证。

[E5] 完成 | GlassWorkspace.swift；Manual/FrameCaptureAudit.swift；verify-mac-frame-capture.sh | `bash scripts/verify-mac-frame-capture.sh --baseline e93292c`；`bash scripts/verify-mac-frame-capture.sh` | 同64卡、60次相机变化：CGRect读取3840→0、frames状态发布60→0；`SEQRA_FRAME_CAPTURE_VERIFIED`；3次打开2次anchor解析（另1次fallback），3次关闭，内容重挂载0 | preference归约3840→3840、合并项7620→7620，并没有降低；仅选中时解析anchor，保持冻结关闭源位置。非全路由人工验收。

[E8] 完成 | WorkSummaryViews.swift、AppSettings.swift、SummaryPersistenceTests.swift、SummaryPersistenceAppFixture.swift、project.pbxproj、verify-mac-summary-persistence.sh | XCTest；`bash scripts/verify-mac-summary-persistence.sh`；summary/prepare-benchmark.py生成的前后同fixture测试 | 100份历史×4096字、120次连续编辑：写入120→1、编码150069527→1250757字节、223.668→3.702ms；4 tests/0 failures；正式入口 `SEQRA_SUMMARY_APPLICATION_TESTS_PASSED` | 500ms防抖；失焦/切版本/离页/正常退出立即提交；失败可见并取消退出。未验证尚未提交的输入法组合文字、强杀/断电或真实磁盘故障。保存格式不变，持续每字停顿超过500ms仍会多次写入。

## E3 / E4 的收益与代价

固定600任务/12分支/6未分配，固定ID/日期。fixture SHA256 `d04beebfa8cd64a9639819a26e0aaa3980207cbd255ca7968b977c154574f4a5`。证据 `canvas/{before,e3,e4}-run-final2.log`，`canvas/geometry-comparison.log`，`canvas/clean-entry.log`。

| 指标 | 原实现 | E3后 | E4后 |
| --- | ---: | ---: | ---: |
| 冷启动至布局稳定（ms） | 483.076 | 473.129 | 706.737 |
| 初始卡片body次数 | 2400 | 1800 | 1296 |
| 30次平移布局计算次数 | 30 | 0 | 0 |
| 30次平移卡片body次数 | 18000 | 0 | 24 |
| 30次平移世界坐标读取 | 0 | 0 | 0 |
| 缩放阶段卡片body次数 | 20400 | 1800 | 2326 |
| 缩放阶段额外世界坐标读取 | 0 | 0 | 6902 |
| 单标题更新卡片body次数 | 600 | 600 | 756 |
| 单标题更新世界坐标读取 | 0 | 0 | 2296 |
| 列表首屏行body次数 | 1200 | 1200 | 28 |

E4让常态平移保留较少重卡，但增加约234ms首次测量，并增加缩放/数据变更时的测量。曾试过常驻GeometryReader的方案，平移产生18062次读取，已弃用；正式实现测量完整且稳定260ms后从视图树卸除reader。旧generation偏好拒绝，迟到observer/缺测observer移除、离屏标题/状态/顺序、完成项过滤、字体变化都有失效路径。没有声称测得内存MB或GPU帧耗时。

三版11阶段逐卡frame容差0.01一致：初始、平移、根卡可见、130%、50%、100%重置、标题修改、离屏修改、隐藏/显示完成、列表返回；隐藏完成513项，其余600项。连线13列、240列宽/16间距/300根卡宽/48连线高度的缩放参数一致。保留原有按钮、菜单、字体、缩放范围及列表返场居中语义。

## 原生窗口与本机检查

- E5：真实应用资源、原生鼠标事件打开3次任务卡；已验证移动后的源坐标、720×400展开卡、源冻结关闭、无源fallback及内容不重挂载。正式前后输出目录 `/tmp/seqra-frame-capture.cYkGnU`、`/tmp/seqra-frame-capture.mnsb0D`。
- E8：正式仓库完整入口日志 `final-summary-entry.log`，实际writer PID63773、reader PID63790；失焦、切历史版本、Escape、离页、可见失败弹窗、点击返回编辑、取消退出保留全文、成功重试退出、第二进程读取均PASS。实际SwiftUI切版本曾暴露回调捕获旧值，已显式使用onChange的新ID；失败实验保留于summary/gui-trace.log。
- 解锁后完整Core/menu回归已通过，覆盖Undo/Redo和备注；回收站Enter/Escape沿用AuditDebtReport.md所列独立原生键盘证据，不把本轮UI截图当作新增键盘验证。

## 验证隔离修正与已知限制

本轮早期原生QA启动曾依赖 `CFFIXED_USER_HOME` 和 `SEQRA_DATA_DIR`。随后发现：Foundation文件路径确实临时化，但macOS cfprefsd仍可能写原bundle ID的账户偏好；原Debug偏好plist的mtime发生变化。没有运行前原偏好副本，无法证明或还原所有启动偏好是否发生语义变化。读取核对没有E8 fixture的两个固定总结ID，不能据此声称全部偏好未动。没有猜测性删除、覆盖或恢复真实偏好。

后续全部应用测试改用每次唯一 `com.seqra.audit.*` bundle ID（构建后检查Info.plist、运行时检查前缀），E8另用唯一总结suite。仅本次audit域可能出现在账户Library/Preferences；不属于产品域。Core入口也已修正，unhosted XCTest拒绝产品bundle ID；README不再宣称CFFIXED能隔离cfprefsd。修正后的产品Debug/Release偏好SHA/mtime对照保存为 `frames/original-preference-comparison.log`。SQLite均为临时库，未操作真实任务库。

早期JSON导出面板试验还曾将完整路径规范为冒号文件名，生成到Documents的一个新QA JSON文件；立即将该自建文件移至 `ui-before/Seqra-tasks.json`，没有覆盖已有文件。正式面板fixture在点击确认前检查实际panel.url必须等于隔离目录中的指定文件。真实目录文件名列表不纳入交付归档。

这些隔离缺口是本轮已发生的验证限制，不能追溯改写成“用户偏好从未触及”。未测试真人VoiceOver、iPhone、真实Release共存、操作系统强杀和断电恢复；也未发布任何产物。

## 首次完整回归与锁屏阻断（历史结果保留）

| 命令 | 实际输出 | 状态 / 证据 |
| --- | --- | --- |
| `npm run verify:mac-tests` | `Executed 61 tests, with 0 failures`；`SEQRA_XCTEST_PASSED` | 通过；final-xctest.log，原xcresult `/tmp/seqra-mac-tests.pnEVuO/SeqraTests.xcresult` |
| `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh` | `BUILD SUCCEEDED`；`Kept Debug app bundle` | 通过；final-build.log；仅Debug构建，没有运行发布打包脚本 |
| `cd server && node scripts/verify-v2-security.js && node scripts/verify-v2-transport.js && node scripts/verify-v2-sync.js` | 三项 `verification passed` | 通过；final-server-security/transport/sync.log |
| `node scripts/verify-packaged-sync.cjs native-mac/build/Debug/Seqra.app/Contents/Resources` | `PASS packaged Node + Express + SQLite + HTTP health + authorized pairing QR + verified TLS health; unauthorized pairing rejected` | 通过；final-packaged.log |
| `node scripts/verify-sync-lifecycle.cjs "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/sync-server" "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/node/bin/node"` | duplicate start / stop and restart twice / LAN port conflict / restart after release 均PASS | 通过；final-lifecycle.log |
| `npm run verify:ios-sync`；`npm run verify:version`；`npm run verify:version-tools` | contract passed；`SEQRA_VERSION_VERIFIED version=2.8.1 build=285`；`SEQRA_VERSION_TOOLS_PASSED` | 通过；final-ios-contract/version/version-tools.log |
| `bash scripts/verify-mac-core-reliability.sh` | `SEQRA_MAC_CORE_TESTS_FAILED: ... summary text edits use native text undo` | 首次锁屏运行未通过；其后menu未执行。解锁后完整Core/menu通过，见下节。final-core.log、core-lock-diagnostic.log |
| `bash scripts/verify-mac-space-performance.sh --native-input` | Command+/−/0三个 `PASS_NATIVE_INPUT`，随后前台守卫拒绝 `front=Optional("com.apple.loginwindow")` | 滚轮/中键/小地图/系统拖放/滑块淡出未验证；canvas/native-open-run2.log |
| `bash scripts/verify-mac-ui-smoke.sh` | `SEQRA_NATIVE_UI_SMOKE_FAILED ... BUTTON_MISSING` | 初始AX无法取得窗口控件，未执行后续主题/JSON面板断言；final-ui-smoke.log，后续helper改为明确报SESSION_LOCKED，不能据此写成通过 |

Core失败进一步诊断：`CORE_WINDOW_STATE active=false keyIsReport=false firstResponderIsEditor=true canUndo=true`。文字撤销栈存在，但生产撤销分发只查看 `NSApp.keyWindow`，锁屏下测试窗不是keyWindow。E8修改前、已核验唯一audit ID的应用在**相同环境**也于相同断言失败（core-baseline-locked/run.log）；没有削弱/跳过断言或将旧成功冒充本轮V-core通过。这项历史阻断已由下节解锁后的完整Core/menu实际通过解除。

手工补充的实际边界：

- 当前完整应用首屏截图 `ui-current/initial.png` 已人工查看：侧栏、今日两张重点卡、列表和图标实际渲染，没有首屏空白；只是视觉观察，不等于点击/VoiceOver通过。
- E5窗口打开/关闭、几何与fallback、E8真实两进程保存验证已完成，详见前文。
- 原生输入fixture已保留真实滚轮/中键/小地图/drag后的SQLite归属、列表滑块活动/淡出断言；锁屏前台守卫在发送鼠标事件**之前**停止。没有向登录窗口发送系统鼠标/拖放。
- 设置页JSON行先前截图已检查与同页备份行样式一致；本轮完整导航、六主题逐一选择、JSON实际确认导入/错误面板仍未通过。新的fixture会在确认前校验隔离URL，旧JSON日期日精度也明确记录；不能把“已写好断言/编译通过”当作交互通过。
- 上述为解锁前的历史结果。用户已回复解锁，随后按顺序补跑，结果见下节。原定命令： `bash scripts/verify-mac-core-reliability.sh`、`bash scripts/verify-mac-space-performance.sh --native-input`、`npm run verify:mac-ui-smoke`，不要并行争抢焦点。普通系统拖放即使通过，也仍需单独验证“拖拽中同时平移导致源卡离屏”的会话保持。

## 提交与边界

- E5：`488537a` — 按需捕获任务卡来源。
- E3：`7f7f096` — 相机与数据派生隔离。
- E8：`1bfc3ea` — 防抖、统一提交和正常退出失败保护。
- E4：`7597145` — 重卡可视区裁剪与列表惰性构造。

只读边界脚本输出 `PROTECTED_ARTIFACTS_UNCHANGED files=1067`、`ARCHIVE_SHA256_VERIFIED files=126 bytes=75710670`、`PROTECTED_SOURCE_AND_DELIVERED_PATHS_UNCHANGED`、`MAIN_UNCHANGED c548e75`、`NO_ADDED_PRODUCTION_TRY_BANG_TRY_OPTIONAL_FATALERROR`、`DIFF_WHITESPACE_CHECK_PASSED`。最初词法检查误把类型名 `SummaryHistoryEntry?` 的子串当成 `try?`，已改为Swift关键词边界匹配并保留该假阳性日志，没有放过真实try?。本轮source diff除必要相机提取外，没有批量格式化。


持久证据：`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-p2`，168文件 / 16862407字节，逐文件SHA256核对。清单SHA256 `7b32a50461183de01b143ca1afd9da001613b68c94663cc9ddc742a3b5d8871d`；索引见 `AuditEvidence.md`。归档不包含构建缓存、真实偏好内容或列出真实Documents文件名的早期AX文本。

最终集成分支的一键复跑：`npm run verify:mac-space-performance` exit0，`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED`；`/tmp/seqra-space-performance.gG4Ouk`。再次测得96/113挂载重卡、28列表行、平移worldReads=0，冷启动718.321ms（上表707ms来自前后同批对照，不混换样本）。该完整入口只使用相机回调和真实布局，不宣称锁屏下系统鼠标已通过。日志和build输出追加于上述归档的 `final-entry/`，4文件，补充清单SHA256 `11f499ca6904f2a236b6fcc4e53631be98d5fe7cb27b40a73946db3d2b1ac56d`。验证工具提交 `f6d2802`。


## 解锁后的本机补验 — 2026-10-13

本节只记录新实际输出，不抹去此前失败。临时证据根目录 `/tmp/seqra-native-audit-unlocked`。这轮解锁补验未改生产界面和业务代码，只完善独立的原生交互测试和证据。

| 命令 / 场景 | 实际结果 | 边界 |
| --- | --- | --- |
| `bash scripts/verify-mac-core-reliability.sh` | exit0；`SEQRA_MAC_CORE_TESTS_PASSED`、`SEQRA_MENU_UNDO_TESTS_PASSED` | `core.log`；实际keyWindow、编辑中/保存后Command-Z/Shift-Command-Z及原生Undo/Redo菜单全部PASS，证实首次锁屏焦点阻断已解除 |
| `bash scripts/verify-mac-space-performance.sh --native-input` | exit0；`SEQRA_NATIVE_CANVAS_INPUT_TESTS_PASSED`、`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | `canvas-input-complete.log`；一次全新fixture `/tmp/seqra-space-performance.qdb5CB`，真实滚轮/中键/小地图/普通及离屏拖放/滑块显隐/PageDown和PageUp均PASS |
| `npm run verify:mac-ui-smoke` | exit0；`SEQRA_NATIVE_UI_SMOKE_PASSED` | `ui-smoke-complete.log`；一次全新fixture `/tmp/seqra-ui-smoke.l3465b`，18任务，六路由、六主题、原生JSON导出/取消/确认/损坏文件错误均PASS |

UI断言覆盖：导出所有任务字段按既有JSON日精度格式相等；取消后原确认框关闭且任务严格不变；确认导入后数据按同一格式相等、成功文案可见；损坏JSON的可见错误和所有任务不变。没有将JSON日精度扩展成毫秒，也没有宣称用户默认文件目录/最近目录恢复得到验证。面板预设隔离目录只注入临时源副本，点击前仍核对真实panel.url等于唯一临时文件。

已证实的测试环境差异：

- 本机把一次CG滚轮展开为16–21个NSEvent；最初拿最后事件与累计位移比较而变红。诊断中真实offset与source frame均为(-66,-66)，最后事件只有(-2,-2)。插桩改为累计实际收到的delta，并独立严格核对offset及frame，增加有限事件静止窗口；未扩大几何容差。
- 单独SpacePage测试窗口原来缺少正式SeqraWindowConfigurator调用的滚动条配置。原生输入fixture补同一个`SeqraScrollAppearance.apply(to:)`，让延迟创建的列表获得正式窗口监控；未改变生产滚动条。
- 展示后再设置折叠NSSavePanel的directoryURL，真实URL曾仍指向旧目录；严格路径守卫拒绝点击。本轮该失败没有生成真实目录文件。测试改为展示前预设临时目录，仍由真实AX选择文件并确认。
- 文件列表异步加载曾导致FILE_ROW_MISSING，增加3秒以内重新读取；确认框按钮销毁后SwiftUI返回-25205。先保留失败并独立取证：`confirmationVisible=false`、`attachedSheet=nil modal=nil tasksEqual=true`。正式测试仅对精确已知sheet/按钮允许这个返回码继续检查，还必须看到原sheet消失和可读的主窗口；原始返回码完整保留，业务数据仍另行断言。

隔离核对：所有新运行均检查唯一`com.seqra.audit.*` bundle并使用临时SQLite。Debug产品偏好size/mtime/SHA256未变。Release偏好在本轮期间发生变化；只读进程清单发现已安装`/Applications/序格.app` PID6056从10月12日即持续运行。本轮未启动或控制该实例；无法仅靠时间相关性确定偏好变化来源，因此不再声称Release偏好全程未变，也没有猜测性恢复它。元数据对照见`product-preferences-comparison.log`，不归档真实偏好内容。

人工查看的单次截图集 `/tmp/seqra-ui-smoke.OVirPM` 与最终入口使用相同生产代码（最终仅进一步加强错误框消失/背景可读断言）。六页面和六主题可见区没有明显裁切、重叠或图标缺失；主题选中描边、主按钮、开关与侧栏高亮一致更新；数据与备份/JSON两行控件对齐完整。确认框明确说明替换、同ID侧数据保留、不可撤销及预先备份；取消蓝色、破坏操作红色。损坏JSON的错误框与背景失败状态均可见。这是截图观察，不能替代VoiceOver、Enter默认键、动态动画或颜色对比率实测；周期截图为周视图，不能用它证明季度边界。

新增逐项验证提交：`0ab3b26 test(mac): verify isolated native JSON panels and alert outcomes`。两次完整入口均出现`SEQRA_NATIVE_UI_SMOKE_PASSED`，最后一次额外包含`PASS UI JSON failure acknowledgment dismisses the error sheet`。


画布补验的独立证据：系统drag pasteboard发生新一轮changeCount，内容为fixture源UUID；拖动中真实滚轮把源卡带到viewport及160pt overscan之外，实际card的onDisappear监测没有触发；最终生产drop target module与拖前快照一致，源任务在内存和重新查询的SQLite中都从分支15变为10，目标任务归属保持不变。不是直接调用生产drop handler。普通拖放和离屏拖放也在E4前`7f7f096`的同600任务对照中通过。

长列表的真实document responder收到PageDown，原生scroll origin从200变成937，再由PageUp回到200，响应者身份保持。旧fixture只把NSScrollView设为firstResponder，却实际仍是NSWindow；已修正该测试前提。独立新旧对照的End事件确实送达，但origin均停在937，实际截图仍在首分支中部；没有把End/Home强行做成新产品行为。Home及键盘到末行未验证。对照失败日志和截图保留在canvas诊断目录，不计为整套通过。

人工查看最终canvas/list三张截图：画布卡片、状态和日期、工具栏及小地图实际渲染，边缘按当前平移位置裁剪；列表行对齐，活动图右侧有细滚动条，静止图对应滚动条消失。截图不测动画帧率，也不证明Tab或VoiceOver焦点链。正式入口的首次沙盒构建因SwiftUI宏插件无法启动而失败，未运行应用；获准图形会话重跑后构建与全部断言通过，两个日志均保留。

新增验证提交：`7a6c4e5 test(mac): verify native canvas gestures and offscreen drag persistence`。解锁补验没有新增生产代码改动。最终边界复查仍为1067个交付文件size/mtime未变、126个归档文件SHA256匹配、其他平台及安装包路径diff为空、main保持c548e75、无新增生产try!/try?/fatalError、diff空白检查通过。这里的交付文件检查是size/mtime比较，不冒充全部文件的密码学内容校验。最终产品偏好元数据对照与前文一致：Debug未变，Release变化来源不能确定。

解锁补验持久证据：`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-unlocked-2026-10-13`，110文件 / 50034312字节，每份源与归档SHA256一致；`SHA256MANIFEST.json`的SHA256为`b51dad0ccc25e2c902bbd7b07d030a43a5a4689f79f18be0a1f746d94bb0f893`。新建独立归档，未覆盖旧证据。包含Core/menu、最终UI与canvas完整输出、人工检查截图、新旧End诊断及失败实验，排除构建缓存、应用二进制、SQLite、真实偏好内容和早期AX文件名列表。

E4首次布局后续优化：见[E4StartupFollowup.md](E4StartupFollowup.md)。新的同主题5+5样本原口径733.471→528.365ms，96张首屏重卡收益保持；本报告473/707ms保留为历史样本，不混入新组。
