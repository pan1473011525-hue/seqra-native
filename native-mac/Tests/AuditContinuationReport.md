# E3 / E4 / E5 / E8 续作记录

2026-10-13；分支 `codex/mac-native-audit-debt`。基线 `e93292c`，本轮不合并、不推送、不发布；版本仍为 2.8.1 / 285。未执行打包脚本，未改签名、公证、内嵌 Node 或其他平台代码。本文补充 `AuditDebtReport.md` 的旧状态；旧失败实验保留，不把它们改写为成功。

证据目录 `/tmp/seqra-native-audit-p2`。所有性能对比使用同一确定性数据集、相同 Debug 插桩；数字是本机单次测量，不能当作帧率或真实用户工作区的保证。真实窗口、原生事件自动化和人工视觉检查分别列出，不能代替真人 VoiceOver 或 iPhone 验证。

## 逐项交付

[E3] 部分 | SpacePage.swift；Manual/SpaceCanvasPerformanceValidation.swift；verify-mac-space-performance.sh；instrument-mac-space-performance.py | `bash scripts/verify-mac-space-performance.sh`；基线副本同命令加 `--baseline` | 600任务、30次相同平移：SpacePage body 30→0，布局计算30→0，分支查询1080→0，卡片body18000→0；循环3930.758→1284.105ms；`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | 循环含固定等待，只以计数衡量派生工作；不宣称FPS；代码和量化已完成，锁屏阻断真实滚轮/中键/小地图验证。相机独立子视图，缩放仍重新排版；207行对等迁移为相机提取的必要挪移，没有批量格式化。

[E4] 部分 | SpacePage.swift | `bash scripts/verify-mac-space-performance.sh --virtualized`；三版同fixture逐卡frame比较 | 对比E3后同600任务：挂载重卡600→96（初始）、600→113（30次平移后）；列表首屏行body1200→28；平移world frame读取0→0；`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | 无限offset画布采用等尺寸占位和可视区裁剪；列表用LazyVStack。首轮及失效时必须测齐，轻量slot仍保留600个，不是整体O(可见项)。代价见下表，不能称所有操作更快；代码和量化已完成，真实系统拖放/长列表滚动仍受锁屏阻断。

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
- 原有回收站 Enter/Escape、Undo/Redo/备注等行为仍需完整Core/menu回归结果；本轮结果在下节记录。

## 验证隔离修正与已知限制

本轮早期原生QA启动曾依赖 `CFFIXED_USER_HOME` 和 `SEQRA_DATA_DIR`。随后发现：Foundation文件路径确实临时化，但macOS cfprefsd仍可能写原bundle ID的账户偏好；原Debug偏好plist的mtime发生变化。没有运行前原偏好副本，无法证明或还原所有启动偏好是否发生语义变化。读取核对没有E8 fixture的两个固定总结ID，不能据此声称全部偏好未动。没有猜测性删除、覆盖或恢复真实偏好。

后续全部应用测试改用每次唯一 `com.seqra.audit.*` bundle ID（构建后检查Info.plist、运行时检查前缀），E8另用唯一总结suite。仅本次audit域可能出现在账户Library/Preferences；不属于产品域。Core入口也已修正，unhosted XCTest拒绝产品bundle ID；README不再宣称CFFIXED能隔离cfprefsd。修正后的产品Debug/Release偏好SHA/mtime对照保存为 `frames/original-preference-comparison.log`。SQLite均为临时库，未操作真实任务库。

早期JSON导出面板试验还曾将完整路径规范为冒号文件名，生成到Documents的一个新QA JSON文件；立即将该自建文件移至 `ui-before/Seqra-tasks.json`，没有覆盖已有文件。正式面板fixture在点击确认前检查实际panel.url必须等于隔离目录中的指定文件。真实目录文件名列表不纳入交付归档。

这些隔离缺口是本轮已发生的验证限制，不能追溯改写成“用户偏好从未触及”。未测试真人VoiceOver、iPhone、真实Release共存、操作系统强杀和断电恢复；也未发布任何产物。

## 本轮完整回归与实际阻断

| 命令 | 实际输出 | 状态 / 证据 |
| --- | --- | --- |
| `npm run verify:mac-tests` | `Executed 61 tests, with 0 failures`；`SEQRA_XCTEST_PASSED` | 通过；final-xctest.log，原xcresult `/tmp/seqra-mac-tests.pnEVuO/SeqraTests.xcresult` |
| `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh` | `BUILD SUCCEEDED`；`Kept Debug app bundle` | 通过；final-build.log；仅Debug构建，没有运行发布打包脚本 |
| `cd server && node scripts/verify-v2-security.js && node scripts/verify-v2-transport.js && node scripts/verify-v2-sync.js` | 三项 `verification passed` | 通过；final-server-security/transport/sync.log |
| `node scripts/verify-packaged-sync.cjs native-mac/build/Debug/Seqra.app/Contents/Resources` | `PASS packaged Node + Express + SQLite + HTTP health + authorized pairing QR + verified TLS health; unauthorized pairing rejected` | 通过；final-packaged.log |
| `node scripts/verify-sync-lifecycle.cjs "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/sync-server" "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/node/bin/node"` | duplicate start / stop and restart twice / LAN port conflict / restart after release 均PASS | 通过；final-lifecycle.log |
| `npm run verify:ios-sync`；`npm run verify:version`；`npm run verify:version-tools` | contract passed；`SEQRA_VERSION_VERIFIED version=2.8.1 build=285`；`SEQRA_VERSION_TOOLS_PASSED` | 通过；final-ios-contract/version/version-tools.log |
| `bash scripts/verify-mac-core-reliability.sh` | `SEQRA_MAC_CORE_TESTS_FAILED: ... summary text edits use native text undo` | 本轮未通过；其后menu未执行。final-core.log、core-lock-diagnostic.log |
| `bash scripts/verify-mac-space-performance.sh --native-input` | Command+/−/0三个 `PASS_NATIVE_INPUT`，随后前台守卫拒绝 `front=Optional("com.apple.loginwindow")` | 滚轮/中键/小地图/系统拖放/滑块淡出未验证；canvas/native-open-run2.log |
| `bash scripts/verify-mac-ui-smoke.sh` | `SEQRA_NATIVE_UI_SMOKE_FAILED ... BUTTON_MISSING` | 初始AX无法取得窗口控件，未执行后续主题/JSON面板断言；final-ui-smoke.log，后续helper改为明确报SESSION_LOCKED，不能据此写成通过 |

Core失败进一步诊断：`CORE_WINDOW_STATE active=false keyIsReport=false firstResponderIsEditor=true canUndo=true`。文字撤销栈存在，但生产撤销分发只查看 `NSApp.keyWindow`，锁屏下测试窗不是keyWindow。E8修改前、已核验唯一audit ID的应用在**相同环境**也于相同断言失败（core-baseline-locked/run.log）；没有削弱/跳过断言或将旧成功冒充本轮V-core通过。恢复交互环境后必须重跑Core+menu。

手工补充的实际边界：

- 当前完整应用首屏截图 `ui-current/initial.png` 已人工查看：侧栏、今日两张重点卡、列表和图标实际渲染，没有首屏空白；只是视觉观察，不等于点击/VoiceOver通过。
- E5窗口打开/关闭、几何与fallback、E8真实两进程保存验证已完成，详见前文。
- 原生输入fixture已保留真实滚轮/中键/小地图/drag后的SQLite归属、列表滑块活动/淡出断言；锁屏前台守卫在发送鼠标事件**之前**停止。没有向登录窗口发送系统鼠标/拖放。
- 设置页JSON行先前截图已检查与同页备份行样式一致；本轮完整导航、六主题逐一选择、JSON实际确认导入/错误面板仍未通过。新的fixture会在确认前校验隔离URL，旧JSON日期日精度也明确记录；不能把“已写好断言/编译通过”当作交互通过。
- 用户解锁回复尚未收到，相关验证保持未验证。解锁后顺序运行 `bash scripts/verify-mac-core-reliability.sh`、`bash scripts/verify-mac-space-performance.sh --native-input`、`npm run verify:mac-ui-smoke`，不要并行争抢焦点。普通系统拖放即使通过，也仍需单独验证“拖拽中同时平移导致源卡离屏”的会话保持。

## 提交与边界

- E5：`488537a` — 按需捕获任务卡来源。
- E3：`7f7f096` — 相机与数据派生隔离。
- E8：`1bfc3ea` — 防抖、统一提交和正常退出失败保护。
- E4：`7597145` — 重卡可视区裁剪与列表惰性构造。

只读边界脚本输出 `PROTECTED_ARTIFACTS_UNCHANGED files=1067`、`ARCHIVE_SHA256_VERIFIED files=126 bytes=75710670`、`PROTECTED_SOURCE_AND_DELIVERED_PATHS_UNCHANGED`、`MAIN_UNCHANGED c548e75`、`NO_ADDED_PRODUCTION_TRY_BANG_TRY_OPTIONAL_FATALERROR`、`DIFF_WHITESPACE_CHECK_PASSED`。最初词法检查误把类型名 `SummaryHistoryEntry?` 的子串当成 `try?`，已改为Swift关键词边界匹配并保留该假阳性日志，没有放过真实try?。本轮source diff除必要相机提取外，没有批量格式化。


持久证据：`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-p2`，168文件 / 16862407字节，逐文件SHA256核对。清单SHA256 `7b32a50461183de01b143ca1afd9da001613b68c94663cc9ddc742a3b5d8871d`；索引见 `AuditEvidence.md`。归档不包含构建缓存、真实偏好内容或列出真实Documents文件名的早期AX文本。

最终集成分支的一键复跑：`npm run verify:mac-space-performance` exit0，`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED`；`/tmp/seqra-space-performance.gG4Ouk`。再次测得96/113挂载重卡、28列表行、平移worldReads=0，冷启动718.321ms（上表707ms来自前后同批对照，不混换样本）。该完整入口只使用相机回调和真实布局，不宣称锁屏下系统鼠标已通过。日志和build输出追加于上述归档的 `final-entry/`，4文件，补充清单SHA256 `11f499ca6904f2a236b6fcc4e53631be98d5fe7cb27b40a73946db3d2b1ac56d`。验证工具提交 `f6d2802`。
