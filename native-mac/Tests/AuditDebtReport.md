# Native audit repair: E–G and follow-up

Branch: `codex/mac-native-audit-debt`, branched from A–D milestone `7be2af1`. A–D delivery is recorded in `AuditP1Report.md`. No merge, push, package overwrite or release. Version stays 2.8.1 / 285.

## Evidence convention

Evidence directory: `/tmp/seqra-native-audit-p1`; durable mirror and SHA256 manifest: `AuditEvidence.md`. X = `npm run verify:mac-tests`; V-core/build/server/pkg are the exact commands in `AuditP1Report.md`. All SQLite fixtures use temporary databases and homes. Performance numbers below are single-run Debug measurements on deterministic equal fixtures, not frame rate or guarantees on user data. Negative experiments remain in the evidence directory.

Final production code: `dc577f9`; test follow-ups include `57c30c3` and `b7829d6`. Final checks:

- X: **57 tests, 0 failures**, `SEQRA_XCTEST_PASSED`; `final-xctest-overlay.log`, `/tmp/seqra-mac-tests.XAO0s0/SeqraTests.xcresult`.
- V-core: `CFFIXED_USER_HOME=/tmp/seqra-native-audit-p1/final-home SEQRA_DATA_DIR=/tmp/seqra-native-audit-p1/final-data bash scripts/verify-mac-core-reliability.sh`: **SEQRA_MAC_CORE_TESTS_PASSED / SEQRA_MENU_UNDO_TESTS_PASSED**; `final-core-overlay.log`, underlying `/tmp/seqra-mac-core.hlesVy/`.
- V-build: `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh`: **BUILD SUCCEEDED**, Debug bundle retained at `native-mac/build/Debug/Seqra.app`; `final-build-overlay.log`.
- V-server: `cd server && node scripts/verify-v2-security.js && node scripts/verify-v2-transport.js && node scripts/verify-v2-sync.js`: all three **verification passed**; `final-server-{security,transport,sync}.log`.
- V-pkg: `node scripts/verify-packaged-sync.cjs native-mac/build/Debug/Seqra.app/Contents/Resources` then `node scripts/verify-sync-lifecycle.cjs "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/sync-server" "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/node/bin/node"`: **PASS packaged Node + Express + SQLite + HTTP health + authorized pairing QR + verified TLS health; unauthorized pairing rejected**; duplicate start/stop/restart/LAN-conflict all **PASS**; `final-packaged-overlay.log`, `final-lifecycle-overlay.log`.
- `npm run verify:ios-sync`, `npm run verify:version`, `npm run verify:version-tools`: contract **passed**, **SEQRA_VERSION_VERIFIED version=2.8.1 build=285**, **SEQRA_VERSION_TOOLS_PASSED**; sync protocol still v5.
- `bash scripts/verify-mac-sync-restart.sh`: independent writer and reader processes each **1 test, 0 failures / TEST EXECUTE SUCCEEDED**; `final-sync-restart.log`.

The first final core run failed the pre-existing note geometry assertion (`final-core.log`, `/tmp/seqra-mac-core.ySRzGp/tests.log`). Diagnostic and settled-layout runs passed, but A–D reproduced an exact 17-point width loss (`P1-final-core.log`, `/tmp/seqra-mac-core.870fif/tests.log`: 328→311, font unchanged). Merely waiting for layout was insufficient. A separate deterministic regression then established AppKit's custom-scroller fallback: `scroll-overlay-before.log` recorded 360×320→343×303, overlay=false, **1 test / 2 failures**. The SDK requires custom overlay scrollers to declare compatibility and draw knob/slot parts. `dc577f9` makes that minimal change; **360×320→360×320, overlay=true**, full 57-test suite and Core/menu pass. The note test now uses production scroll/window configuration and retains frame/font/glyph/scroll equality plus an overlay assertion. Intermediate failed fixture/diagnostic runs are preserved (`final-core-production-scroll.log`, `final-core-configured-window.log`, `note-scroll-ancestry-diagnostic.log`). The E6 scanner did not cause the original unconfigured fixture failure; the baseline custom-scroller compatibility omission was independently reproduced. Actual knob visibility during prolonged native scrolling remains a manual check.

[B-追加回归] 完成 | PlannerStore、SettingsView、SyncInFlightEditTests、verify-mac-sync-restart.sh | X；重启脚本；A–D独立工作树X | 原实现2 tests/7 failures复现在途新编辑被回执覆盖；修复后在途新值保留并待下次推送，版本2→3后清pending；HTTP第二批503时第一批落库、第三批不发送、重试只补余下2条；两进程重启仍保留空间/分支新名字 | `B-sync-followup/EVIDENCE.md`。回补到A–D为cb0288e，技术债分支80f4190；整份回执丢失后的版本冲突仍可见，未加入自动覆盖或冲突解决UI。

## Performance: one row per requested item

[E1] 完成 | PlannerStore、TaskMutationPerformanceTests | X `-only-testing:SeqraTests/TaskMutationPerformanceTests` | 1,500条：排序3578.726→60.021ms、索引重建3000→1；远端合并2086.330→62.631ms、1500→1；回执3622.521→419.516ms、1500→1；撤销1256.312→62.431ms、1500→1；before/after均TEST SUCCEEDED | E1/baseline-final.log、patched.log；含SQLite写入，未测渲染帧率。

[E2] 完成 | PlannerStore、SpacePage、CanvasLayoutRevisionTests | X `-only-testing:SeqraTests/CanvasLayoutRevisionTests` | 1,000任务、300次比较98.86925→0.018334ms；仅备注修改引发画布动画300→0；2 tests/0 failures | E2/tests-final.log；布局关键字段revision替代数组比较，数据索引原有重建中计算；未测整页滚动帧率。

[E3] 完成 | SpacePage相机子视图及固定600任务原生fixture | verify-mac-space-performance.sh | 30次平移body/布局30→0，分支查询1080→0，卡片body18000→0 | 本轮完整指标、真实输入及限制见AuditContinuationReport.md；本行替代旧unhosted资源缺失时的未做状态，旧失败证据保留。

[E4] 完成 | SpacePage可视区裁剪、等尺寸slot、列表LazyVStack | verify-mac-space-performance.sh --virtualized | 600重卡→初始96/平移后113，首屏列表body1200→28；11阶段逐卡frame一致 | 冷启动473→707ms，失效测量有额外成本；解锁后真实离屏拖放落库/保活、滑块显隐、PageDown/PageUp通过；End新旧均不响应，Home未验证。详见AuditContinuationReport.md。

[E5] 完成 | GlassWorkspace anchor按需解析 | verify-mac-frame-capture.sh前后同fixture | CGRect读取3840→0、状态发布60→0；SEQRA_FRAME_CAPTURE_VERIFIED | preference归约仍3840，非FPS；前次无效实验保留，正式原生实验见AuditContinuationReport.md。

[E6] 完成 | SeqraComponents、ScrollAppearanceCoalescingTests、ScrollOverlayMetricsTests | X `-only-testing:SeqraTests/ScrollAppearanceCoalescingTests`，原实现加SEQRA_SCAN_BASELINE对照 | 同521节点、121次窗口更新：扫描121→1、访问节点63047→527；later_scroll_configured=true；before/after均1 test/0 failures | E6/before.log、after.log；固定100ms合并窗口，实际新增scroll view仍处理；追加overlay兼容性回归修复17点侵占（上文），也独立回补A–D但未带入节流。未做长时间人工滑块可见性/淡出对照。

[E7] 完成 | TaskPage、TaskPagePerformanceTests | X `-only-testing:SeqraTests/TaskPagePerformanceTests` | 同3,200条、各组有序ID一致：全部10.603→7.125ms；待安排4.207→0.881；长期未更新4710.257→2.371；待确认3961.456→1.622；TEST SUCCEEDED | E7/measurement.log；一次过滤/分组/子任务聚合，Date一次；数据派生耗时，非SwiftUI帧率。

[E8] 完成 | SummaryHistory防抖/统一commit、实际AppDelegate退出保存与失败取消 | XCTest+verify-mac-summary-persistence.sh+同fixture基准 | 120→1写，223.668→3.702ms；实际两进程完整重读PASS | 输入法未提交组合/强杀断电/真实磁盘失败未验证；详见AuditContinuationReport.md。

[E9] 完成 | SQLitePlannerRepository、SQLiteDatabase、ChangeTokenPerformanceTests | X `-only-testing:SeqraTests/ChangeTokenPerformanceTests` | 同20,000条、200次安静轮询236.924→0.312ms；200次设备心跳+轮询340.084→316.186ms，任务token变化均0；2 tests/0 failures | E9/cache-baseline-valid.log、cache-patched-valid.log；自连接/外连接写入、重开和删除可检测。仍保留原COUNT/MAX令牌的非最大值/同时间编辑盲区与tasks-only语义；持续写入仍需扫描。

## Dead-code groups

每组删除前后均有rg引用清单、单独提交、Swift 6编译。下面的“部分”表示代码已清理，但用户要求的逐项手工冒烟尚未全部完成；不能仅凭编译称行为中立已完全验证。F-small/REPORT.md、F-free-canvas/report.md、F-cycle-calendar/report.md、F-today-weekly/report.md、F-theme/EVIDENCE.md保存详细命令和证据。

[F-自由画布] 部分 | 删除4个文件及PBX引用；调整两个退役API测试 | X（排除独占窗口测试）+ V-build | 52 tests/0 failures；BUILD SUCCEEDED；删除后符号rg无匹配 | F-free-canvas-integrated-tests.log；旧数据库表和C6/C7清理保留，六类实际生产SQLite错误测试保留；手工冒烟待记录。

[F-ContextPanel] 部分 | ContextPanelView仅保留生产任务卡1811→844行；GlassWorkspace去参数；Core宿主改测真实卡 | Swift 6 build + 最终V-core | BUILD SUCCEEDED；4路由均PASS compact task detail fits production card width / renders persisted note / keeps separate step/note scrolling / preserves route；核心和菜单均通过 | F-context/preservation-proof.log证明共享备注/步骤/拖拽/文件夹主体不变；原有模型断言保留。卡片截图已查看，两列、内容与动作存在；透明测试宿主不等同完整实机玻璃背景，手工菜单全覆盖仍未做。

[F-画布监听器] 部分 | SpacePage删两个无实例化监听器及私有probe，204行 | 独立build-for-testing + 最终V-core | F-small/01-canvas-trackers/build.log：TEST BUILD SUCCEEDED；rg无实例化 | 中键平移、缩放、小地图的手工冒烟待记录。

[F-Cycle日历] 部分 | CyclePage删不可达日历链，220行 | 独立build-for-testing + 最终V-core | TEST BUILD SUCCEEDED；body/gantt保留部分逐字节相同 | F-cycle-calendar证据；季度边界自动测试保留，手工冒烟待记录。

[F-Today周块] 部分 | TodayPage删不可达每周/弹窗/统计链，406行 | 独立build-for-testing + 最终V-core | TEST BUILD SUCCEEDED；今日/focus生产路径逐字节保留证明 | F-today-weekly证据；手工冒烟待记录。

[F-Data成员] 部分 | DataPage modeSwitcher/statusBuckets/monthDay及私有死类型，58行 | 独立build-for-testing + 最终V-core | F-small/02-data-members/build.log：TEST BUILD SUCCEEDED；rg仅原定义 | 周期导航/分布手工冒烟待记录。

[F-Store及JSON] 部分 | 删visibleTasks/summary及私有排序死链132行；Settings接回JSON导入/导出，PlannerStore可见失败和实际库安全备份 | X含JSONSettingsTests + 最终V-core | JSONSettingsTests 2 tests/0 failures；同ID侧数据保留；备份失败不导入 | save()发现seedDemoDataIfNeeded真实裸调用，保留；JSON功能按用户选择保留，导入仍替换任务集合且需确认；设置视觉/文件面板手工冒烟待记录。

[F-AppShell] 部分 | 去unused contextPanel参数及selectedTaskForContext；Core测试改测真实workspace宽度 | 独立build-for-testing + 最终V-core | F-small/06-shell-parameter/build.log：TEST BUILD SUCCEEDED | 删除的测试参数实际从未被AppShell渲染，替换为真实两栏布局断言；最终窗口回归另记。

[F-Theme] 部分 | CanvasAppearance/SeqraTheme及调用点统一token | Swift 6 build-for-testing + X + 最终V-core | 48项颜色/间距表达式映射一致；画布12/8/5圆角独立保留；TEST BUILD SUCCEEDED | F-theme/TOKEN-MAPPING.md；原ThemeManager来源相同，未改视觉数值；真实截图对照待记录。

[F-NoteColor] 部分 | PlannerModels与两个sheet删background/signal及两个menu helper，37行 | 独立build-for-testing + 最终V-core | F-small/04-note-color-members/build.log：TEST BUILD SUCCEEDED；删除前无属性读取 | 保留存储noteColor和live调色盘；手工冒烟待记录。

[F-Repository] 部分 | 删loadModules/saveModules和ensureDefaultSpace，58行 | 独立build-for-testing + 最终V-core | F-small/07-repository-members/build.log：TEST BUILD SUCCEEDED；只有协议/实现无调用 | 空间/分支仍走当前SpaceModuleRecord路径；手工冒烟待记录。

[F-状态颜色] 部分 | Settings删1声明9写入、无读取的syncServerStatusColor | 独立build-for-testing + 最终V-core | F-small/03-sync-status-color/build.log：TEST BUILD SUCCEEDED | 同行可见状态和提示写入保留；服务启停视觉待记录。

[F-旧widget] 部分 | 6文件外部归档，含两个脚本；索引SHA256 | 归档复制后SHA校验 + native-mac引用rg + 最终V-core | 6 files / 14296 bytes，生产零引用 | RepositoryArchive-legacy-widget.json；不改历史、不迁移真实旧widget数据；手工冒烟待记录。

## Repository and interaction hygiene

[G1] 部分 | native-mac/version.json、verify-version/tools、package-manifest、package前置一行、server版本镜像、README | npm run verify:version；npm run verify:version-tools；ios contract；V-server | SEQRA_VERSION_VERIFIED version=2.8.1 build=285；7 mirrors故意漂移均拒绝；manifest路径穿越/篡改/重复/软链/覆盖均拒绝；SEQRA_VERSION_TOOLS_PASSED | 未改协议v5；旧安装包SHA256SUMS的../引用已确认、原DMG校验相符，但按禁止覆盖约束保留原文件；新工具供未来交付使用，未运行打包脚本。

[G2] 完成 | 95个AI技能/评审文件外部归档；.gitignore、RepositoryArchive-ai-tooling.json | 逐文件复制后SHA256比对 | 95 files / 1950635 bytes，全部匹配后才移除原文件 | 用户明确批准扩展目录；归档位置见RepositoryArchivePolicy.md，未重写历史。

[G3] 完成 | 25个≥1MiB设计产物外部归档；忽略规则、SHA索引、RepositoryArchivePolicy | 逐文件SHA256、git ls-files清单 | 25 files / 73745739 bytes；docs/verification现分支198 files / 24091070 bytes保留 | 仅未来增量规则与归档方案；不宣称历史.git缩小，无异地备份保证；旧链接需通过索引定位。

[G4] 部分 | 九个UI文件15个新增label、stepper命名、颜色/图标状态、回收站键盘确认入口 | X + Debug build；静态控件逐项核对 | BUILD SUCCEEDED；32候选中26纯图标声明均有显式/调用者语义名称 | G4/report.md；首次unhosted AX实验只读到AX_HOST []，未证明VoiceOver通过；最终真实QA窗口能读到日期导航/路由/新建空间等语义名，但非全树覆盖。G5已验证CmdShiftDelete和Tab/Delete打开确认，Enter不删、Escape取消；VoiceOver及所有控件仍未全面验证。

[G5] 完成 | 生产TrashPage未改序 | bash /tmp/seqra-native-audit-p1/G5/reproduce.sh（实际底层build/open命令见G5/report.md） | SEQRA_TRASH_KEYBOARD_EXPERIMENT_PASSED；清空和单项均DEFAULT BUTTON none；Enter后sheetVisible=true remainingSQLiteTasks=1；Escape关闭 | macOS 27.0.1（26A434）的真实AppKit合成键盘事件，未测试其他OS/人手/VoiceOver。框架按role将取消先显示，因此按用户“若Enter删除才改”要求保留顺序。

[G6] 部分 | AppSettings读SMAppService.status；ThemeManager保留旧自定义配置并提示；TaskEdit负责人；Data/Trash准确文案 | X + Debug build | 集成TEST SUCCEEDED | 实际登录项系统授权/旧主题渲染迁移未验证。当前Escape源码已走cancel/remove draft，与旧审核描述不同，本次保留；真正键盘Escape待冒烟。旧主题保留而非静默删除，但尚未实现完整视觉迁移。

## Remaining manual/device checks

`Tests/README.md`中的全部外观验收要求继续有效。自动化窗口测试不是人工VoiceOver或真实iPhone同步。本报告只在获得对应证据后把行改成通过；解锁后Space中键平移/缩放/小地图、普通及离屏拖放、Settings JSON原生面板/确认/错误均已通过；六路由/六主题可见区域截图已检查，详见AuditContinuationReport.md。仍未验证：真实iPhone Space改名同步、真实Release共存、完整VoiceOver/Tab焦点链、Home及键盘到列表末行、备份进程强杀恢复；截图不等于全状态视觉验收。


## Smoke status and repository boundary

| Check | Actual evidence | Status |
| --- | --- | --- |
| Core task/card edits, note draft/undo/redo, focus, persistence, shell layout | final-core-overlay.log: Core and menu pass | Automated pass |
| Four-route compact card content and independent note/step scrolling | Core assertions and /tmp/seqra-compact-context-{today,cycle,task,data}.png | Automated pass; one screenshot visually inspected |
| Trash keyboard confirm/cancel and Enter safety | G5/final-experiment.log; real scene + SQLite assertions | Automated native event pass |
| Settings common styles and six theme swatches | ui-smoke/settings-window.png, isolated QA app PID48729 | Visually inspected before the final overlay fix; JSON pane/file dialogs not inspected |
| Primary Data route controls' accessibility names | Initial real QA AX snapshot showed previous/next period, route counts and new-space names | Limited observation; no full VoiceOver claim |
| Space pan/zoom/minimap, every menu, JSON dialogs and import confirmation | CUA inventory timed out twice; subsequent native QA window no longer exposed any AXWindow | Not completed |
| Real phone, real Release co-running, process-kill restore | No real-data/device run | Not verified |

QA launch used `open -n -W native-mac/build/Debug/Seqra.app --env CFFIXED_USER_HOME=/tmp/seqra-native-audit-p1/ui-smoke/home --env SEQRA_DATA_DIR=/tmp/seqra-native-audit-p1/ui-smoke/data --args --seqra-glass-qa --seqra-demo-data --seqra-route=settings`; screenshot only that process's window2565 using `screencapture -x -l 2565`. It was closed by terminating the exact QA PID after the window was absent. No production app process was targeted.

Final boundary check: `PROTECTED_ARTIFACTS_UNCHANGED files=1067`; `ARCHIVE_SHA256_VERIFIED files=126 bytes=75710670`; `PROTECTED_SOURCE_AND_DELIVERED_PATHS_UNCHANGED`; `MAIN_UNCHANGED c548e75`. Added production diff has no try!/try?/fatalError. The two original DEBUG try! lines remain. Package signing/Node-source logic is unchanged. No history rewrite. Large deletion counts include the separately approved AI/design/widget archive; they are not formatting churn.


2026-10-13 续作：E3/E4/E5/E8、更新后的本机检查和测试偏好隔离缺口披露以 `AuditContinuationReport.md` 为准。早期 `CFFIXED_USER_HOME` 启动并不能证明账户产品偏好未写入；后续原生fixture使用唯一audit bundle ID。原报告的历史输出保留。
