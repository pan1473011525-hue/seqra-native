# Native audit repair: A–D

Branch: `fix/mac-native-audit-p1`, from `main c548e75`; code milestone `ca05f27`. No merge/push/release/version bump. E/F/G continue on a separate branch.

## Commands and evidence

- X = `npm run verify:mac-tests`: shared unhosted XCTest bundle, disposable home/database, Swift 6. Final D4 run: **43 tests, 0 failures**, `SEQRA_XCTEST_PASSED`; `/tmp/seqra-native-audit-p1/D4-integrated-tests.log`.
- V-core = `bash scripts/verify-mac-core-reliability.sh`, final run prefixed with `CFFIXED_USER_HOME=/tmp/seqra-native-audit-p1/D-home SEQRA_DATA_DIR=/tmp/seqra-native-audit-p1/D-data`: **SEQRA_MAC_CORE_TESTS_PASSED / SEQRA_MENU_UNDO_TESTS_PASSED**. Evidence `/tmp/seqra-native-audit-p1/D-core.log`; underlying `/tmp/seqra-mac-core.qQfqVq/`.
- V-server = in `server`, `node scripts/verify-v2-security.js && node scripts/verify-v2-transport.js && node scripts/verify-v2-sync.js`. All three **verification passed**, `/tmp/seqra-native-audit-p1/D-server-{security,transport,sync}.log`.
- V-build = `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh`: **BUILD SUCCEEDED**, `/tmp/seqra-native-audit-p1/D-build.log`.
- V-pkg = `node scripts/verify-packaged-sync.cjs native-mac/build/Debug/Seqra.app/Contents/Resources`, then `node scripts/verify-sync-lifecycle.cjs "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/sync-server" "$PWD/native-mac/build/Debug/Seqra.app/Contents/Resources/node/bin/node"`: **PASS packaged Node + Express + SQLite + HTTP health + authorized pairing QR + verified TLS health; unauthorized pairing rejected**; four lifecycle PASS lines. Logs `D-packaged.log`, `D-lifecycle.log` in the same evidence directory. Package script was not run.
- `npm run verify:ios-sync`: **Seqra iOS sync and recovery contract verification passed.** Protocol remains v5; no iOS source changes.

## Per-item delivery

[A1] 完成 | project.pbxproj、shared SeqraTests scheme、Tests 四个旧入口/TestWorkspace/README、新回归、scripts/verify-mac-tests.sh、package.json | X；干净 main 导出仅应用 A 后执行同命令 | 6 tests/0 failures；隔离副本故意把季度末计算 -1 改成 -2 后 1 test/2 failures、exit 1；还原后 6/0 | A1-clean-green.log、A1-mutation-red.log、A1-restored-green.log；外观字符串断言经用户同意转 Tests/README 手工清单，并未声称自动验证视觉。
[B1] 部分 | DatabaseModels、SQLiteDatabase/PlannerRepository、PlannerStore、SettingsView、WorkspaceVersionTests、verify-v2-sync.js | X + V-server | PASS workspace rename versions 1 -> 2 -> 3; stale Space and Module edits rejected；本地版本重开仍保存，拒绝可见并防后续拉取抹掉冲突 | 未做真实 iPhone 联机。核对当前 main 实际允许缺 version，用户描述的缺 version 必拒断言并不存在；本次保留服务端现有校验语义，Mac 始终回传真版本。
[B2] 完成 | ServerConnectionService、DTO、SettingsView、server/index、transport/ios contract scripts、WorkspaceBatchTests | X + V-server + ios contract | 351 tasks accepted in 3 batches above 100 KiB；over 1 MiB rejected with 413；Swift 350+step fixture 4 batches、边界多一条拆块 | 客户端按真实编码 UTF-8 512 KiB 分批，server 1 MiB 给编码/传输余量并限制内存；单实体过大明确报错。未做实体超过上限时字段切片；iPhone实机未测。
[B3] 完成 | SyncTimestamp/DTO、全部原ISO formatter调用点、repository/store/settings/summary/glass、TimestampRegressionTests | X + V-core | PASS remote millisecond tombstone survives mergeRemoteTasks and SQLite close/reopen；带/不带小数和+08:00均通过，坏deleted_at抛错 | Date精确断言以毫秒输入为准；写出统一UTC毫秒。
[C1] 部分 | AppBrand、SettingsView、ServerConnectionService、server/db、verify-sync-data-isolation脚本、SyncDataIsolationTests | X；bash scripts/verify-sync-data-isolation.sh | 独立Debug/Release临时HOME服务均正常，ps环境目录不同，busy_timeout=5000；真实Release路径ls前后逐字节一致 | 真用户Release服务未启动。Debug默认13100/13101，Release仍3100/3101；Release路径仍/Users/monarch/Library/Application Support/Seqra。证据C1-isolation-final.log，/tmp/seqra-data-isolation.Got5NF/release-{before,after}-ls.txt。
[C2] 完成 | 三个SQLite repository、SQLiteReadFailureTests | X | 7种查询注入中途SQLITE_INTERRUPT全部抛错，未返回截断数组；集成24/0 | SQLITE_BUSY明确错误并保留5秒timeout，未另加无限重试；全仓同类循环检索已处理。
[C3] 完成 | 三个SQLite repository、DTO/Store/Settings、InvalidIdentity/RemoteIdentityTests | X | PASS invalid SQLite task/canvas identities are logged and skipped on repeated reads without adding rows；malformed tombstone remains an explicit error | 非法记录保留原库，仅读取跳过，未替用户修数据；无UUID读取兜底造ID。
[C4] 完成 | PlannerMigration、SQLitePlannerRepository、CoreReliabilityTests、LegacyMigrationTests | X | PASS persisted legacy migration marker prevents resurrection after permanent delete and reopen；failed legacy import rolls back tasks and completion marker together | 历史JSON不删除；缺JSON或SQLite已有数据时也持久化结束决定，之后显式用户导入仍可用。
[C5] 完成 | SQLiteDatabase、SQLiteBackupService、SchemaMigrationTests | X | 4项：DDL前快照包含WAL；注入迁移失败回滚；备份失败阻止DDL；结构修复保留同步元数据 | 为B1新增列的安全前提提前提交。结构修复只归一旧别名、不代表用户编辑，注释明确不参与同步；不降低server_meta现有版本。
[C6] 完成 | SQLitePlannerRepository、PermanentDeletionTests | X | PASS single and batch permanent deletion leave no placement or canvas orphan rows；failed task delete restores placement and canvas rows in the same transaction | 新删除路径清关联行；未批量清理历史孤儿行。
[C7] 完成 | SQLitePlannerRepository、PlannerMigration、JSONImportSideDataTests | X | PASS JSON replacement preserves matching folder/activity data and removes only absent tasks and relations | 显式导入保持替换任务集合语义，同ID更新保留侧数据；不在导入集合的任务及侧数据仍按删除语义清理。UI按用户决定在技术债分支接回。
[C8] 完成 | server请求体/错误/路由/身份、三个verify-v2脚本、ios contract | V-server + ios contract | 空/array/null/坏JSON=400；GET在query_only仍200且时间/版本不变；SQLite细节脱敏；LAN仅列/删除自己，desktop可管理全部 | POST/PUT/PATCH需JSON对象，iOS无body DELETE兼容；验签→nonce顺序不变。内部日志保留诊断栈，对外不泄露SQL/路径。
[D1] 完成 | CycleDerivation、CyclePage、QuarterGanttBoundaryTests | X + V-core | Q3/Q4 92天为14列，最后一天bar和today marker均断言通过 | 没有真实日历等到9/30或12/31；测试注入这两个日期。
[D2] 完成 | AppState统一动作及所有focus调用点、CrossPageFocusTests | X + V-core | task/cycle/space路由在查看昨天、缓存今天时写入仍属于昨天；今天原placement保留 | 通过共享真实动作测试，未逐菜单手点。
[D3] 完成 | AppState、RouteWorkspaceView、TodayPage、CyclePage、CalendarRolloverTests | X + V-core | PASS same-day activation preserves browsing; midnight/wake resets today and cycle together | NSCalendarDayChanged及didBecomeActive已接入；跨日靠注入时间验证，未实际等待午夜。初次SDK名字编译失败已修正并重跑通过。
[D4] 部分 | SQLiteBackupService、BackupRestoreSafetyTests | X + V-core | 5 tests/0 failures：4连接同inode、WAL安全备份、目标排除保留/文件名日期排序、中止复制回滚、写锁失败后重新打开 | 选(b)无UI。使用SQLite原位事务消除move/copy缺主库窗口，不再删WAL/SHM，因此不需要额外恢复中标记；未实际kill进程或跨Node进程恢复。未来UI需暂停业务写入/同步并重载各Store。

## Stage checks and limits

Baseline: core/menu首次通过；iOS contract通过。沙盒下Swift宏插件失败，使用批准的隔离目录/Xcode执行后正常。

B、C均实际跑了完整命令：V-server、V-build、V-pkg通过，V-core分别出现撤销焦点/备注几何断言失败；原main二进制的隔离对照也出现撤销断言失败。D阶段暂停其他NSWindow实验后串行V-core/menu全部通过。不能把先前失败抹掉；后续UI测试必须串行。B生命周期首条调用因相对Node路径ENOENT，改绝对路径后通过，未削弱校验。

D最终完整回归：V-core + V-server + V-pkg全部通过，XCTest 43/0。真实iPhone同步、真正Release服务共存、所有README手工外观行仍未验证，因此当前报告不是发布批准。

Protected artifact check: `PROTECTED_ARTIFACTS_UNCHANGED files=1067`（路径/大小/纳秒mtime与开工快照一致）。安装包与签名/公证/Node来源逻辑未改。`git diff main --unified=0 -- native-mac/Seqra`新增行检索无try!/try?/fatalError/强制解包。未修改seqra-ios/ios/android/windows-tauri，未做历史重写。

## Follow-up incorporated before final handoff

The A–D branch additionally contains `cb0288e` (in-flight sync edits), `ead228f` (stable measurement baseline), `6a5dc97` (cross-process regression) and `9a666cd` (custom overlay scroller compatibility). E/F/G cleanup and performance changes remain exclusively on `codex/mac-native-audit-debt`.

[B1/B2 follow-up] 完成 | PlannerStore、SettingsView、SyncInFlightEditTests、scripts/verify-mac-sync-restart.sh | X；bash scripts/verify-mac-sync-restart.sh | 旧行为2 tests/7 failures：旧回执/后拉取覆盖在途新编辑；修复后任务保留pending、新空间/分支名跨两个进程仍保留，下次version2→3才清pending；HTTP第二批503时第一批已持久化，重试只发剩余2条 | 不自动解决整份回执丢失后的version conflict；保持可见并保留本地值，未新增冲突决策UI。B1真实iPhone联机仍未验证。

[A1 follow-up] 完成 | CoreReliabilityTests、ScrollOverlayMetricsTests、SeqraComponents、PBX | X + V-core | 独立反证旧自绘滚动条把内容360×320变为343×303、overlay=false，1 test/2 failures；兼容性修复后360×320保持、overlay=true；未删尺寸/字体/字形/滚动断言 | AppKit SDK明确要求自绘子类声明overlay兼容并用drawKnob/drawKnobSlot；仅此小修复回补，未带入E6节流。滚动中滑块绘制/淡出长期体验未做人工验证。

A–D final independent worktree command `npm run verify:mac-tests` → **47 tests, 0 failures / SEQRA_XCTEST_PASSED**, `/tmp/seqra-native-audit-p1/P1-final-xctest-overlay.log`, `/tmp/seqra-mac-tests.E7H9fW/SeqraTests.xcresult`. Then `CFFIXED_USER_HOME=/tmp/seqra-native-audit-p1/P1-final-home SEQRA_DATA_DIR=/tmp/seqra-native-audit-p1/P1-final-data bash scripts/verify-mac-core-reliability.sh` → **SEQRA_MAC_CORE_TESTS_PASSED / SEQRA_MENU_UNDO_TESTS_PASSED**, `P1-final-core-overlay.log`.

Failures retained: initial follow-up core captured note width328→311 (`P1-final-core.log`); waiting alone did not remove the issue. Deterministic scroller regression identified the AppKit fallback; final overlay fix and representative test window pass. See `AuditDebtReport.md` on `codex/mac-native-audit-debt` for the full failure chain. Earlier B/C failed window runs and D green run remain in this report; no failure was silently erased.

Final verification evidence is mirrored to `/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence`; `AuditEvidence.md` records its manifest hash. This is a reviewable patch branch, not a release/device acceptance claim.
