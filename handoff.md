# 序格 Seqra Handoff

## Current State

- **Current git branch**: `feature/ios-desktop-sync` (based on `main`).
- **Working tree**: Uncommitted — all 1.4.0 sync + iOS Phase 1-5 plus Codex stability pass and 1.4.1 package metadata.
- **Version**: `1.4.1` everywhere (AppBrand, package.json/package-lock, package script, Xcode MARKETING_VERSION).
- **Latest DMG**: `安装包/Seqra-1.4.1-arm64.dmg` — rebuilt after bundled sync-server packaging; VALID, `hdiutil verify` checksum valid. Mounted DMG inspection confirmed `序格.app` contains `Resources/sync-server` and `Resources/node/bin/node`, with `server/data` excluded.
- **Post-package sync work**: iOS tombstone deletion sync plus desktop-only color/order preservation fixes are now included in the rebuilt 1.4.1 DMG.
- **Latest date-sync repair**: 2026-07-01 found due-date corruption root cause: desktop/iOS DTOs parsed planner `yyyy-MM-dd` date fields with ISO formatters and fell back to `Date()`, which caused desktop dates to become 2026-06-30 and iOS dates to become 2026-07-01 after round-trip sync. Fixed desktop/iOS DTOs to parse/emit `start_date` and `due_date` as `yyyy-MM-dd`; timestamps remain ISO. Server `sync.js` and `api.js` now normalize incoming planner date fields to pure days. Live DB dates were restored from `~/Library/Application Support/Seqra/backups/seqra-20260630-092525.sqlite` after creating `seqra-before-date-repair-20260701.sqlite`; restored examples include `剪辑水花青年班录课视频` due `2026-07-31`, `小马可衍生形象制作` due `2026-07-15`, and `西安全新旗舰店拍摄` due `2026-07-15`.
- **Latest iOS visual fix**: 2026-07-01 removed odd lines above/below the board/todo top segment controls by moving the header and segment controls outside the SwiftUI `List`; task rows remain inside `List`. Segment border opacity was softened.
- **Latest installed builds**: iOS Debug build was installed and launched on iPhone `卤鸡爪` (`28D36254-E2F2-59E9-AED1-30942B44C034`). Rebuilt `安装包/Seqra-1.4.1-arm64.dmg`, verified with `hdiutil`, installed its `序格.app` to `/Applications`, and started the bundled sync server from the installed app resources. `http://127.0.0.1:3100/health` reports `ok=true`, `service=seqra-lan-server`, and `syncGuardVersion=ios-desktop-field-guard-2026-06-30b`.
- **Latest iOS sort fix**: 2026-07-01 fixed board/todo card order changing while scrolling under the same selected sort mode. Root cause was incomplete Swift `sorted` comparators for equal deadline/priority/status values. `ContentView.swift` now uses one stable comparator for board and todo, with fallback keys: due day, desktop `sortOrder`, localized title, then UUID. iOS Debug build passed, and the updated app was installed/launched on iPhone `卤鸡爪`.
- **Latest iOS settings work**: 2026-07-01 added real settings subpages for `回收站`, `通知设置`, and `关于我们`. The recycle bin lists deleted/tombstone tasks and supports swipe-to-restore; restore clears `deletedAt`, removes queued delete tombstones, marks the task `pendingUpdate`, and updates the pending push count. Notification settings currently persist local toggles only; real iOS notification scheduling is still a later phase. Debug build/install/launch on iPhone `卤鸡爪` passed after this step.
- **Latest iOS display-name work**: 2026-07-01 changed the iOS generated Info.plist display name and in-app About/Settings labels so the phone shows `序格` instead of `Seqra iOS`. Built `Info.plist` reports `CFBundleDisplayName = 序格`. Bundle identifier remains `com.local.Seqra-iOS`, and the Xcode target/product artifact name remains `Seqra-iOS` to avoid breaking current pairing/install paths.
- **Latest iOS week/settings fix**: 2026-07-01 changed iOS board period filtering to match desktop: planner weeks start on Monday, and tasks display when `startDate...dueDate` overlaps the selected period instead of only when `dueDate` falls inside it. Settings rows below the top connection card now share one row component vocabulary with aligned icon columns, consistent icon/text spacing, custom action pills, and hidden system `NavigationLink` chrome to remove duplicate right-side arrows.
- **Latest iOS task detail/editor UX**: 2026-07-01 added a board `未完成 / 已完成` completion filter, restored note snippets on todo cards, and made board/todo cards tappable into a flatglass task detail sheet. Detail shows textual progress/status only, not percentages. Added edit and mark-complete actions; mark-complete stamps pending sync metadata. Reworked the iOS task editor from default Form controls into grouped flatglass panels with task info, date range, priority, textual progress/status, card color, and note fields. The board completion filter now lives as a compact menu pill in the `周期任务` section header instead of occupying a separate top row. Todo is back to unfinished tasks only, with filters scoped to unfinished states; completed tasks no longer enter deadline groups. Board/todo top control containers are height-locked to reduce tab-switch jitter, then tightened to reduce the empty gap before task cards. Latest polish swapped trailing swipe actions so delete is the outermost action, unified Settings bottom value pills, removed the remaining custom right chevrons so those pills align to the same right edge as sync action pills, changed editor priority/progress/card-color choices to consistent full-width capsules, changed editor dates to tappable fixed `yyyy-MM-dd` capsules that open a graphical date picker sheet, replaced the module picker with a matching gray option capsule, returned the `保存` toolbar action to plain text like `取消`, matched the todo sort button icon to the board sort icon, and replaced all remaining small SwiftUI system menus with custom compact popovers whose width is based on the longest option text. The project now includes `.agents/skills/impeccable/`, and the local context script plus detector run successfully for the full iOS app folder. `SyncService.pendingTasks/needsPush` are explicitly `@MainActor`, resolving the previous Swift concurrency build warning. Signed device Debug build passed; latest build installed and launched on iPhone `卤鸡爪`.
- **Latest Mac sync-service work**: 2026-07-01 company-network port report was a stale UI error message, not a dead server. Verified `/health` works on `127.0.0.1:3100` and `10.100.31.188:3100`; Settings now replaces old startup-failure text after a successful start/health check. Rebuilt `安装包/Seqra-1.4.1-arm64.dmg`, `hdiutil verify` VALID.
- **Latest iOS delete-sync finding**: desktop auto-refresh works for newly uploaded tasks; when deletion did not auto-sync, the Mac DB had no recent `delete` sync_events or new `deleted_at`, so the issue is on the iOS tombstone upload path rather than the desktop 2-second watcher.
- **Runtime note**: If `/health` on port 3100 does not include `syncGuardVersion: ios-desktop-field-guard-2026-06-30b`, an old Node sync service is still running and must be stopped/restarted.

## ⚠️ Known Issues (not introduced this session)

1. **设置页崩溃** — 原路径为 `AppSettings.launchAtLoginToggleValue` → `SMAppService.status()` → `xpc_pipe_create` SIGTRAP。Codex stability pass 已移除设置页打开时的 `SMAppService.status` 读取，登录项状态暂以 UserDefaults 兜底；仍建议后续真机验证开关 register/unregister 行为。
2. **便签编辑无法退出** — Codex 已在 2026-06-30 修复 `TaskCardView` 的 AppKit 便签编辑退出逻辑：点击便签外、Esc、⌘Enter、firstResponder 释放都会结束编辑；事件监听会在视图拆卸时清理。`./scripts/build-native-mac.sh` 已通过。建议下一步实际运行 app 做一次手动点击验证。
3. **画布打开崩溃** — `ScrollEnvironmentStorage` → `ObservationTracking` SIGSEGV at 0x404fc00000000008. macOS 26.5 + Xcode 26.6 环境。SwiftUI 框架 bug。建议外层包 `.clipped()` 或去除嵌套 ScrollView。

## Completed: macOS 1.4.0 Sync Foundation

| 文件 | 改动 |
|------|------|
| `server/src/routes/api.js` | POST/PUT/DELETE tasks/modules, version 乐观锁 |
| `server/src/routes/pairing.js` | **新建** 配对码/设备 CRUD |
| `server/src/routes/sync.js` | **新建** sync push/changes/status |
| `server/src/index.js` | 注册 pairing + sync 路由 |
| `server/src/config.js` | DB_PATH → Mac App SQLite |
| `server/src/schema.js` | 已有 DB 时只补 server_meta |
| `PlannerModels.swift` | +updatedAt/version/syncStatus/lastModifiedBy |
| `DatabaseModels.swift` | +ServerTaskDTO/ServerDeviceDTO + 映射 |
| `PlannerRepository.swift` | +loadTasksChangedSince |
| `SQLitePlannerRepository.swift` | loadTasks 读取 sync 字段 |
| `PlannerStore.swift` | stamp(), reloadFromDatabase(), NotificationCenter seqraSyncCompleted |
| `ServerConnectionService.swift` | +fetchTasks/pushTasks/generatePairing 等 10+ 方法 |
| `SettingsView.swift` | **完整重写** — WiFi/IP 检测、node 启动、QR 弹窗、设备管理、拉取/推送按钮 |
| `AppBrand.swift` / `package.json` / `package-native-mac.sh` | version → 1.4.0 |
| `native-mac/Seqra.xcodeproj/project.pbxproj` | MARKETING_VERSION → 1.4.0 |

## Completed: Codex Stability Pass — 2026-06-30

| 文件 | 改动 |
|------|------|
| `server/src/schema.js` | 初始化不再在已有 `server_meta` 时提前返回；始终创建同步表、索引、默认数据，并对旧 Mac SQLite 补 `users/projects/tasks` 兼容列 |
| `SQLiteDatabase.swift` | Mac SQLite schema 新增 `server_meta`、`sync_events`、`devices`，并补同步/server 兼容迁移 |
| `DatabaseModels.swift` | `ScheduleItemRecord` 从 `PlannerTask` 映射时保留 `version/syncStatus/lastModifiedBy` |
| `SQLitePlannerRepository.swift` | 软删除时递增版本并记录 `last_modified_by` |
| `AppSettings.swift` / `SettingsView.swift` | 设置页打开时不再读取 `SMAppService.mainApp.status`，避免已知 SIGTRAP 路径 |
| `ios/Seqra-iOS/.../TaskModels.swift` | iOS SwiftData 任务新增同步元数据字段 |
| `ios/Seqra-iOS/.../SyncService.swift` | iOS DTO 带版本/更新时间/删除/同步状态；push 使用配对 deviceId，只发送 pending/未同步任务，accepted 后回写版本 |
| `ios/Seqra-iOS/.../ContentView.swift` | 配对后保存 deviceId；push 后应用 accepted/rejected 结果 |

### Verification

- `node --check server/src/schema.js` ✅
- `node --check server/src/routes/sync.js` ✅
- temp-HOME server schema open verified `server_meta/sync_events/devices` creation ✅
- `./scripts/build-native-mac.sh` ✅
- iOS Swift typecheck via `xcrun swiftc -typecheck ...` ✅
- `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -destination generic/platform=iOS -derivedDataPath ios/build/DerivedData CODE_SIGNING_ALLOWED=NO build` reached asset catalog compilation, then failed on local Xcode/CoreSimulator runtime availability: `No available simulator runtimes for platform iphonesimulator`. Swift source typecheck passes separately.

### Remaining Sync Follow-ups

1. Conflict UI remains minimal: iOS marks conflict metadata but does not present a resolution screen.
2. Previously overwritten desktop task colors cannot be inferred automatically from the current corrupted DB state; restore from backup or manually reselect colors if needed.

## Completed: Desktop Note Editor Fix — 2026-06-30

| 文件 | 改动 |
|------|------|
| `TaskCardView.swift` | `PlainNoteTextView` 改用 `DismissibleNoteNSTextView`，支持 Esc / ⌘Enter 退出编辑 |
| `TaskCardView.swift` | 编辑中安装本地鼠标事件监听，点击便签区域外会结束编辑并让点击继续传递给目标控件 |
| `TaskCardView.swift` | `dismantleNSView` 清理事件监听并释放 firstResponder，避免编辑态残留导致按钮无法点击 |

### Verification

- `./scripts/build-native-mac.sh` ✅

## Completed: iOS Tombstone Sync — 2026-06-30

| 文件 | 改动 |
|------|------|
| `ios/Seqra-iOS/.../ContentView.swift` | iOS 列表删除改为 soft delete：写入 `deletedAt`、`pendingDelete`、`updatedAt`、`lastModifiedBy = ios`，不再直接删除 SwiftData 行 |
| `ios/Seqra-iOS/.../SyncService.swift` | 拉取请求改为 `includeDeleted=1`；push 后优先应用 server 返回的完整 task DTO；保存 `note_color` 但不在 iOS 正常 push 中提交桌面颜色字段 |
| `ios/Seqra-iOS/.../TaskModels.swift` | 新增 `TaskItem.apply(...)`，用于把权威 server task 写回本地；新增 `noteColorRaw` 保存桌面卡片颜色 |
| `server/src/routes/sync.js` | accepted push item 返回完整 `task`；收到 `deleted_at` 时记录 delete 事件；accepted 行强制 `sync_status = synced` |

### Verification

- `node --check server/src/routes/sync.js` ✅
- `./scripts/build-native-mac.sh` ✅
- iOS Swift typecheck via `xcrun swiftc -typecheck ...` ✅

### Next Suggested Acceptance

1. iOS 删除一条已同步任务。
2. iOS 点推送到电脑。
3. Mac 点同步刷新或重载数据库，确认任务进入回收/删除状态。
4. Mac 再拉取到 iOS，确认被删任务不会重新出现在 active 列表。

## Completed: iOS Desktop Field Sync Guard — 2026-06-30

| 文件 | 改动 |
|------|------|
| `ios/Seqra-iOS/.../SyncService.swift` | iOS 正常任务 push 不再提交 `note_color` / `sort_order`，手机端不再覆盖桌面专属的卡片颜色和手动排序 |
| `ios/Seqra-iOS/.../SyncService.swift` | 拉取改为合并远端任务；本地 `pendingCreate/pendingUpdate/pendingDelete/conflict` 任务不会被拉取结果覆盖，避免删除墓碑在推送前丢失 |
| `ios/Seqra-iOS/.../ContentView.swift` | 拉取按钮改用 `mergeRemoteTasks`；列表删除按当前可见非删除任务取索引 |
| `server/src/routes/sync.js` | iOS 旧 payload 若带默认 `note_color = paper` 或 `sort_order = 0`，服务端保留已有桌面值；删除 tombstone 先于版本冲突处理，只更新删除元数据，不碰颜色/排序 |
| `server/src/routes/health.js` | `/health` 和 `/version` 返回 `syncGuardVersion`，用于确认当前运行服务不是旧代码 |

### Verification

- `node --check server/src/config.js && node --check server/src/routes/health.js && node --check server/src/routes/sync.js` ✅
- Local HTTP sync simulation: default iOS color/order payload preserves desktop fields; stale iOS delete writes `deleted_at` ✅
- `./scripts/build-native-mac.sh` ✅
- iOS Swift typecheck via `xcrun swiftc -typecheck ...` ✅

### Acceptance Notes

1. 更新后的代码会阻止后续 iOS 同步继续把桌面颜色覆盖成默认色。
2. 如果某些桌面任务颜色已经被旧同步覆盖，当前数据里已没有原颜色来源，需要从备份恢复或手动重新选择颜色。
3. 手机端删除同步到电脑后是软删除：桌面端会进入 `回收站`，不是永久删除；现有回收站自动清理周期仍是 15 天。
4. 验收删除链路时，建议顺序为 iOS 删除任务 → iOS 推送 → Mac 主界面等待自动刷新，确认任务进入回收站、不再复活、不再跳到最前方。

## Completed: Sync UX Simplification — 2026-06-30

| 文件 | 改动 |
|------|------|
| `PlannerRepository.swift` / `SQLitePlannerRepository.swift` | 新增 `changeToken()`，用于检测共享 SQLite 是否被同步服务写入 |
| `PlannerStore.swift` | 每 2 秒轻量检查数据库令牌；手机 push 后 Node 写库，Mac 主界面自动 reload，无需再进设置点击同步；轮询实现已从 RunLoop `Timer` 改为 Swift concurrency task |
| `SettingsView.swift` | 手机同步区新增 `启动服务` / `停止服务` / `刷新服务`；刷新会清理端口 3100 的旧监听进程再启动新服务 |
| `ServerConnectionService.swift` | 健康检查要求 `syncGuardVersion`，避免旧 Node 服务继续被当成可用服务 |

## Completed: iOS Delete Upload Hardening — 2026-06-30

| 文件 | 改动 |
|------|------|
| `ios/Seqra-iOS/.../TaskModels.swift` | 新增 `TaskItem.markDeleted()`，统一写入 `deletedAt`、`updatedAt`、`pendingDelete`、`lastModifiedBy = ios`，递增本地 `version`，并清空 `lastSyncedAt` |
| `ios/Seqra-iOS/.../SyncService.swift` | push 筛选改为 `needsPush`：除 pending/未同步任务外，只要本地 `updatedAt` 晚于 `lastSyncedAt`，也会上传；删除墓碑不会因状态字段异常而漏发 |
| `ios/Seqra-iOS/.../ContentView.swift` | 分类列表删除和最近任务上下文菜单删除都走 `markDeleted()`，避免不同入口写入的墓碑字段不一致 |
| `ios/Seqra-iOS/.../SyncService.swift` | pull 合并改为按 `updatedAt` 判断：只保护真正比远端新的本地 pending 新建/编辑；显式拉取时不再让本地 `pendingDelete` 墓碑隐藏桌面仍可见的任务，避免“拉取 14 项、本机显示 0 项” |
| `ios/Seqra-iOS/.../ContentView.swift` | pull 成功提示新增本机可见数量，例如“拉取 14 项任务，本机显示 14 项”，便于定位数据层和 UI 层差异 |
| `ios/Seqra-iOS/.../ContentView.swift` | 手机端首页新增 `回收站`；删除任务后保留 `deletedAt` 墓碑并进入回收站，推送时会和主界面任务一起纳入本地变更集合 |
| `ios/Seqra-iOS/.../ContentView.swift` | 最近任务和分类任务列表增加显式删除按钮；删除后显示“已标记删除，待推送 X 项”，推送后显示待推送数量/成功数量，便于判断是本地没标记还是服务端没接收 |
| `ios/Seqra-iOS/.../ContentView.swift` | 手机端回收站支持“恢复任务”；恢复会清空 `deletedAt`、递增版本、标记 `pendingUpdate`，下一次推送可把恢复状态同步回桌面 |
| `ios/Seqra-iOS/.../SyncService.swift` | 正常任务 DTO 显式发送 `deleted_at = null`，避免从手机回收站恢复后桌面端旧 `deleted_at` 残留 |
| `ios/Seqra-iOS/.../PendingDeleteQueue.swift` | 新增 `UserDefaults` 待删墓碑队列；删除动作同时写 SwiftData 和队列，防止 SwiftData 查询刷新/子页面状态不同步导致 push 显示 0 项 |
| `ios/Seqra-iOS/.../ContentView.swift` | 主界面 active 列表会隐藏待删队列中的任务，回收站会合并显示待删队列；分类页删除改为回调首页统一 `markDeleted()` |
| `ios/Seqra-iOS/.../SyncService.swift` | `pendingTasks(from:)` 公开给 UI 复用，push 前会合并 SwiftData 本地任务和待删队列 tombstone |
| `ios/Seqra-iOS/.../ContentView.swift` | iOS 主界面重构为 `看板` / `待办` / `设置` 三栏；底栏改成浮动 flatglass/liquid 风格但不做高光玻璃 |
| `ios/Seqra-iOS/.../ContentView.swift` | `看板` 新增周/月/季度/全览、周日期选择、搜索、排序、添加任务、周期总结和新的任务卡片样式 |
| `ios/Seqra-iOS/.../ContentView.swift` | 任务卡显示任务名称、模块、负责人、截止日期、优先级、状态进度和便签内容；编辑/删除改为左滑动作 |
| `ios/Seqra-iOS/.../ContentView.swift` | `待办` 改为按 deadline 分组：已逾期、今天截止、明天截止、本周稍后、以后，并保留搜索/状态筛选 |
| `ios/Seqra-iOS/.../ContentView.swift` | `设置` 承载配对状态、配对按钮、拉取、推送、主题切换、通知和关于入口 |
| `native-mac/Seqra/SettingsView.swift` | 启动同步服务时优先使用 App 内置 `Resources/sync-server` 和 `Resources/node/bin/node`，开发目录仅作为 fallback |
| `scripts/build-native-mac.sh` / `scripts/package-native-mac.sh` | 代码签名前嵌入 server 代码、node_modules 和单文件 Node；排除 `server/data`，避免把本机数据库打进交付包 |

### Verification

- `./scripts/build-native-mac.sh` ✅
- `node --check server/src/config.js && node --check server/src/routes/health.js && node --check server/src/routes/sync.js` ✅

## Completed: iOS UI Feedback Pass — 2026-07-01

| 文件 | 改动 |
|------|------|
| `ios/Seqra-iOS/.../ContentView.swift` | 底栏改为更薄、更贴近底部的 Apple Music-like flatglass 样式；内容上滑后收起为右下圆形按钮，点击展开 |
| `ios/Seqra-iOS/.../ContentView.swift` | `看板` 去掉左上周期菜单、周日期条、任务总结和周期数量；保留并上移加高 `周/月/季度/全览` 分段控制 |
| `ios/Seqra-iOS/.../ContentView.swift` | `看板` 搜索改为图标按钮，与排序、新增同排；搜索通过轻量输入提示完成 |
| `ios/Seqra-iOS/.../ContentView.swift` | `待办` 搜索改为图标按钮；三点按钮实装为排序菜单；状态分段控制高度与看板周期按钮一致 |
| `ios/Seqra-iOS/.../ContentView.swift` | 看板/待办任务卡去掉右侧文字优先级和底部百分比进度，保留状态 pill |
| `ios/Seqra-iOS/.../ContentView.swift` | 任务卡背景按桌面端 `paper/sage/sky/lavender/wheat/peach` 卡片色映射为磨砂玻璃加浅色 wash，提升与页面底色的区分 |

### Verification

- `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -configuration Debug -destination 'platform=iOS,id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ios/build/DerivedData build` ✅
- `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 ios/build/DerivedData/Build/Products/Debug-iphoneos/Seqra-iOS.app` ✅

## Completed: iOS Add Task and Card Sizing Fix — 2026-07-01

| 文件 | 改动 |
|------|------|
| `ios/Seqra-iOS/.../ContentView.swift` | 新增 `TaskEditorRoute`，用 `sheet(item:)` 明确区分 `new` 和 `edit(task)`，避免新增任务时沿用上一次编辑对象状态 |
| `ios/Seqra-iOS/.../ContentView.swift` | 卡片左侧竖条颜色改回按优先级显示：高红、中橙/黄、低绿；卡片背景继续按桌面端卡片色显示 |
| `ios/Seqra-iOS/.../ContentView.swift` | 新建任务明确写入 `pendingCreate`、`lastModifiedBy = ios`、`lastSyncedAt = nil` 和 fresh timestamps |
| `ios/Seqra-iOS/.../ContentView.swift` | 任务保存从 `try?` 改为 `do/catch`，保存失败会弹出错误提示 |
| `ios/Seqra-iOS/.../ContentView.swift` | 新建保存成功后回调首页，清空搜索、切到 `全览`、选中任务截止日期，并把新任务合并到可见缓存，避免 SwiftData 查询刷新延迟导致“保存了但看不到” |
| `ios/Seqra-iOS/.../ContentView.swift` | active/deleted 任务显示改为合并 SwiftData、本次拉取缓存和本次新建缓存，而不是本地查询非空时忽略缓存 |
| `ios/Seqra-iOS/.../ContentView.swift` | 看板/待办任务卡使用固定高度，标题、元信息和便签在卡片内部截断，不再因内容长短改变卡片大小 |

### Verification

- `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -configuration Debug -destination 'platform=iOS,id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ios/build/DerivedData build` ✅
- `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 ios/build/DerivedData/Build/Products/Debug-iphoneos/Seqra-iOS.app` ✅
- `xcrun devicectl device process launch --device 28D36254-E2F2-59E9-AED1-30942B44C034 com.local.Seqra-iOS` ✅

## Completed: Mac Sync Service Status Message Fix — 2026-07-01

| 文件 | 改动 |
|------|------|
| `native-mac/Seqra/SettingsView.swift` | `startServer()` 成功后会写入当前 `/health` 地址并覆盖旧的红色失败提示，不再残留 `npm install` 假错误 |
| `native-mac/Seqra/SettingsView.swift` | 配对前健康检查成功时清空旧 `syncMessage`，避免网络切换后旧错误继续显示 |

### Verification

- `curl --noproxy '*' http://127.0.0.1:3100/health` ✅ returned healthy `seqra-lan-server`
- `curl --noproxy '*' http://10.100.31.188:3100/health` ✅ returned healthy `seqra-lan-server`
- `ps -p 14278 -o pid,ppid,stat,etime,command` ✅ confirmed `/Applications/序格.app/Contents/Resources/node/bin/node src/index.js`
- `./scripts/build-native-mac.sh` ✅
- `./scripts/package-native-mac.sh` ✅
- `hdiutil verify 安装包/Seqra-1.4.1-arm64.dmg` ✅ checksum VALID
- `xcodebuild -list -project ios/Seqra-iOS/Seqra-iOS.xcodeproj` ✅ — scheme `Seqra-iOS` is present.
- `xcrun devicectl list devices` ✅ — detected iPhone `卤鸡爪` (`28D36254-E2F2-59E9-AED1-30942B44C034`).
- `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -configuration Debug -destination 'platform=iOS,id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ios/build/DerivedData build` ✅.
- `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 ios/build/DerivedData/Build/Products/Debug-iphoneos/Seqra-iOS.app` ✅ — installed bundle `com.local.Seqra-iOS`.
- `xcrun devicectl device process launch --device 28D36254-E2F2-59E9-AED1-30942B44C034 com.local.Seqra-iOS` ✅.
- Rebuilt, reinstalled, and relaunched the iOS app again after the pull-visibility merge fix ✅.
- Rebuilt, reinstalled, and relaunched the iOS app again after the explicit-pull `pendingDelete` restore fix ✅.
- Rebuilt, reinstalled, and relaunched the iOS app again after adding the phone-side 回收站 and delete/restore diagnostics ✅.
- Rebuilt, reinstalled, and relaunched the iOS app again after adding the persistent pending-delete queue fallback ✅.
- `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -configuration Debug -destination 'platform=iOS,id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ios/build/DerivedData build` ✅ after the three-tab UI redesign.
- `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 ios/build/DerivedData/Build/Products/Debug-iphoneos/Seqra-iOS.app` ✅ after the three-tab UI redesign.
- Automatic `devicectl` launch after the UI redesign was blocked by Codex usage-limit approval; manually open Seqra on iPhone for visual acceptance.
- `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh` ✅ — Debug `.app` contains bundled `sync-server` and `node/bin/node`.
- `./scripts/package-native-mac.sh` ✅ — rebuilt `安装包/Seqra-1.4.1-arm64.dmg`; `hdiutil verify` VALID.
- Mounted `安装包/Seqra-1.4.1-arm64.dmg` and inspected `序格.app` ✅ — bundled `Resources/sync-server`, `Resources/node/bin/node`, and no `Resources/sync-server/data`.

### Current iOS Delete Acceptance Focus

1. 手机端先拉取桌面任务，确认列表正常显示。
2. 在最近任务或分类列表里点任务行右侧垃圾桶，确认提示变为 `已标记删除，待推送 1 项` 或更高。
3. 点 `推送到电脑`。如果提示 `待推送 1 项，1 项任务已同步到电脑`，Mac 应自动刷新并把该任务放进桌面回收站。
4. 如果删除后仍提示待推送 `0 项`，先确认安装的是 23:12 后的新包；新版已加入待删队列，正常不会再因 SwiftData 刷新问题变成 0。
5. 如果待推送大于 0 但成功为 0，问题在服务端接收/版本冲突或旧端口服务，需要优先点桌面设置里的 `刷新服务` 后重试。

## Completed: iOS Phase 1-5

| 文件 | 说明 |
|------|------|
| `ios/Seqra-iOS/Seqra-iOS.xcodeproj/` | Xcode 工程, iOS 26.5, SwiftUI |
| `ios/Seqra-iOS/Seqra-iOS/SeqraApp.swift` | +modelContainer |
| `ios/Seqra-iOS/Seqra-iOS/ContentView.swift` | Dashboard + 扫码 + 拉取/推送 |
| `ios/Seqra-iOS/Seqra-iOS/Models/TaskModels.swift` | @Model + SeedData |
| `ios/Seqra-iOS/Seqra-iOS/Scanner/QRScannerView.swift` | AVFoundation QR 扫码 |
| `ios/Seqra-iOS/Seqra-iOS/Network/PairingService.swift` | POST /api/v1/pairing/verify |
| `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift` | GET/POST tasks + DTO 映射 |
| `ios/Seqra-iOS/Seqra-iOS/Assets.xcassets/` | AppIcon 1024x1024 |

### iOS 验收状态
| Phase | 状态 |
|-------|------|
| 1 空壳 + 真机 | ✅ 安装到 iPhone "卤鸡爪" |
| 2 SwiftData | ✅ 持久化 |
| 3 扫码配对 | ✅ 配对成功 |
| 4 只读同步 | ✅ 拉取电脑任务 |
| 5 写入同步 | ✅ 推送到电脑（需点同步刷新） |
- Windows Tauri: Rust SQLite repository integrated (rusqlite bundled), replacing localStorage for Tauri runtime.
- SQLite path: `%APPDATA%/Seqra/seqra.sqlite` (Windows) / `~/Library/Application Support/Seqra/seqra.sqlite` (macOS dev).
- Frontend still uses `PlannerRepository` boundary; `App.tsx` does not access SQLite/localStorage directly.
- Browser dev keeps `localStorage` fallback.
- No LAN sync, no account system, no Task Canvas Windows port, no backup/restore UI in this phase.
- Native main-board task note editor now shares the exact same outer container, padding, typography, and fixed height between display and editing states; entering note edit mode should only reveal the cursor without moving card content.
- Sidebar quick views now follow a range-first workflow: `当前周期`, `未完成`, and `已完成`. `未完成` / `已完成` respect the selected week/month/quarter/all range.
- The floating add-task button uses a custom task-card-plus glyph instead of the generic system plus icon.
- Motion polish:
  - `codex/motiontest` was merged into `main` with merge commit `397d76df`.
  - `native-mac/Seqra/SeqraMotion.swift` centralizes selection, press, hover, reveal, and grid animations.
  - Main-board range navigation, current-view return, module changes, import reset, task-grid filtering/insertion/removal, empty-state reveal, task-card hover, drag-handle reveal, and canvas reset/fit viewport now use the shared motion tokens.
  - Drag/resize frame-by-frame updates remain non-animated to avoid jitter.
- Task card canvas entry polish:
  - Canvas entry now works from passive card areas instead of relying on the date/header affordance alone.
  - Full task cards use a delayed hover reveal: a slim vertical side pill is shown by default, then edit/delete or restore/delete buttons appear after a short hover delay.
  - Compact overview cards intentionally do not use this hover reveal; they keep the simpler context-menu flow.
  - Canvas text items now rotate around their own center, matching image item rotation.
  - Known follow-up: text rotation is usable, but the apparent anchor can still sit closer to the text baseline/bottom center than the true glyph visual center. Later polish should measure the displayed glyph bounds more precisely and rotate around the intersection of the actual horizontal and vertical visual midlines.
  - This is a visual/interaction polish only; PlannerStore, repositories, SQLite schema, and Task Canvas data logic are unchanged.
- Settings branch:
  - `settingtest` adds the first native macOS settings page.
  - Entry is in the macOS app menu directly under "关于序格", with `⌘,` as a shortcut.
  - Settings UI lives in `native-mac/Seqra/SettingsView.swift`; persisted settings and AppKit window/login-item bridging live in `native-mac/Seqra/AppSettings.swift`.
  - Implemented settings:开机自启动、点击 X 时退出/隐藏后台、恢复窗口位置、启动默认视角、默认周期视图、新任务默认模块/负责人、当前视图是否显示已完成、自动每日备份、备份保留数量、打开数据/备份目录、立即备份、外观、任务密度、减弱动效。
  - Real behavior wiring:
    - Startup daily backup now respects automatic-backup and retention settings.
    - Main-window close uses the configured X-button action.
    - Dock reopen restores the hidden main window.
    - New-task sheets use configured default module and owner.
    - Main task filtering honors the completed-task visibility setting.
    - Task density and reduced-motion settings affect the live UI.
  - Dark theme pass:
    - `native-mac/Seqra/SeqraTheme.swift` centralizes adaptive light/dark color tokens.
    - Appearance settings now include `深色模式` in addition to system and light.
    - Dark styling is wired through the main planner, sidebar controls, summary panel, empty states, date picker, module popovers/sheets, settings window, add/edit task sheets, and Task Canvas.
    - Main-window appearance is bound to the settings `@AppStorage` value and applies `NSApp.appearance`, so light/system/dark changes now refresh live without restarting.
    - Task cards now use no-gradient tinted frosted-glass layers in both light and dark modes, with retained priority strips and readable text.
    - Note colors now map to six frosted-glass choices: 月雾青、冷湖蓝、薄藤紫、烛金琥珀、樱雾粉、雾钢蓝. Existing raw values are preserved to avoid data migration.
    - The inline "颜色" field no longer shows the extra small color dot; color swatches remain in picker menus.
    - Flat-glass sidebar buttons no longer draw the extra 1px white top highlight overlay that read as an unintended border line in dark mode.
    - Add-module now uses a compact popover: one module-name field plus a smaller lightweight external checkmark confirm button. Enter or the checkmark adds, while outside click/Esc dismisses without creating a module.
    - Task-card hover action strips are adaptive: dark cards keep the white strip, while light cards use a subdued frosted gray-black strip so the reveal handle remains visible without becoming loud.
    - Task-card hover uses a low-cost local effect only on the hovered card. The global pointer tracker, per-card geometry calculation, radial gradient, neighboring-card falloff, and scroll listener were removed to keep scrolling smooth on lower-end Macs.
    - The retained hover affordance is a restrained full-card surface wash, subtle stroke, and small shadow; text/content layers remain unscaled. In light mode the hover keeps the gray-blue material wash and the original stroke/shadow strength, with only the wash opacity reduced so frosted cards do not darken as much.
    - Task Canvas default black/gray text adapts to readable theme text in dark mode, and new text items default to a light text color when the effective appearance is dark.
  - Sorting controls:
    - Main toolbar now includes a custom flat-glass sort selector next to density/date controls. The selector shows the active mode directly in a fixed-width blue inner button and opens a text-only glass popover instead of the system menu. Supported modes: 默认/手动、开始日期、截止日期、优先级、状态、模块、负责人.
    - Flat-glass selected states now share a 4pt inner inset across segmented controls, quick-view controls, sort controls, and density controls. Week-day chips intentionally keep a full-card active fill because they are independent date cards, not one segmented control.
    - Sort mode and direction persist through `AppSettings` user defaults. The direction toggle is disabled in 默认 mode because that mode represents the manual drag order.
    - The previous 添加时间 sort was renamed to 开始日期 and now compares the task card `start` date directly. The raw setting value remains compatible with the earlier build so existing preferences migrate silently.
    - Drag reorder remains available only in 默认 mode, avoiding accidental order writes while viewing a computed sort.
  - Verification: `./scripts/build-native-mac.sh` passed on 2026-06-29 after replacing the hover light field with the low-cost local hover effect, passed again after the final light-mode gray-blue wash opacity tuning, and passed after adding task sorting controls. `./scripts/package-native-mac.sh` rebuilt `安装包/Seqra-1.3.4-arm64.dmg` on 2026-06-29 with task sorting controls included, and `hdiutil verify` reported the checksum is valid. The build can still print local CoreSimulator/Xcode cache warnings, but the macOS app target succeeds.

- Project path: `/Users/monarch/Documents/工作快速排期`
- Native SwiftUI macOS app using SwiftUI + AppKit. The previous Electron build has been fully retired (archived in `docs/legacy-electron-and-widget.md`).
- App display name: `序格`.
- English product/build name: `Seqra`.
- Current package version: `1.3.5`.
- Latest DMG target: `安装包/Seqra-1.3.5-arm64.dmg` (built and verified)
- Product design context: `PRODUCT.md`.
- Data storage:
  - Native macOS source of truth: SQLite at `~/Library/Application Support/Seqra/seqra.sqlite`.
  - Data path: `UI -> PlannerStore -> PlannerRepository -> SQLitePlannerRepository -> seqra.sqlite`.
  - `LegacyJSONPlannerRepository` remains for old JSON migration, import/export, and startup fallback.
  - Legacy JSON file remains named `native-planner.json` for import/export compatibility, now under `~/Library/Application Support/Seqra/`.
  - On first 1.1.3 launch, if `~/Library/Application Support/Seqra/` is missing and the old support directory exists, the app copies the old directory into the new one and preserves the old directory.
  - Bundle identifier remains `com.local.xiaomaplan.native` intentionally so macOS upgrade identity and existing preferences are not reset.
- Phase 3 LAN server: Node.js + Express on `0.0.0.0:3100` (read-only API only, no auth, no sync yet).
- Key design docs: `docs/SYNC_DESIGN.md`, `docs/server-security.md`, `docs/backup-restore.md`.
- Legacy history archived in: `docs/legacy-electron-and-widget.md`.

## Windows Phase 1 - Rust SQLite Repository - 2026-06-27

- Current branch: `test/windows-installer-validation`.
- Branch purpose: verify Windows packaging and installer build readiness before Windows host testing.
- Packaging: `npm run dist:win` (native Windows PS), `npm run dist:win:mac-cross` (macOS cross).
- Bundle targets: NSIS + MSI.
- Baseline verified: `npm run build` ✅, `cargo check` ✅.
- Pending: full `tauri build` on Windows host for installer generation.
- Added `rusqlite` (bundled), `uuid`, `chrono` to Cargo.toml.
- `db.rs`: Database struct with Mutex<Connection>, schema init, default seed, load/save tasks+modules, backups, JSON export/import.
- Tauri commands: `load_planner_data`, `save_planner_data`, `export_planner_json`, `import_planner_json`, `create_manual_backup`, `list_backups`.
- SQLite path: `%APPDATA%/Seqra/seqra.sqlite` (Windows), `~/Library/Application Support/Seqra/seqra.sqlite` (macOS dev).
- Legacy migration: copy `%APPDATA%/小马排期/xiaoma-planner.sqlite` → new path if new DB missing.
- Frontend `TauriPlannerRepository` invokes Tauri commands; browser dev keeps localStorage fallback.
- Backup: `create_manual_backup` uses VACUUM INTO, `list_backups` scans backups dir, prunes to 14.
- All CRUD operations persisted through `save_planner_data`.
- No LAN sync, account system, Task Canvas, or restore UI.
- Verification: `cargo check` passed, `npm run build` passed.
- Pending Windows host testing for full runtime and installer packaging.

## Seqra Task Canvas v1.4 Rotation - 2026-06-26
- 复制/粘贴保留 rotation。
- 不新增 SQLite 字段。
- 当前仍不支持精确旋转碰撞、旋转后裁切、导出画布。

## Seqra Task Canvas v1.3 Text Formatting - 2026-06-26

- `task_canvas_items` 新增文字样式字段：text_font_size、text_color、text_bold、text_italic、text_alignment。
- 向后兼容迁移：旧数据库启动时 ALTER TABLE 补齐字段，已有数据默认 17pt/黑色/左对齐。
- 选中文字元素时工具栏显示样式控件：字号增减、B/I 切换、6 色色板、左中右对齐。
- 文字渲染应用字号、加粗、斜体、颜色、对齐方式。
- 复制/粘贴保留文字样式。
- 不影响主任务表、图片元素。

- 图片资产管理规则：
  - 图片导入时复制到 `canvas-assets/`，SQLite 只存 imagePath。
  - 删除元素只软删除记录，不删除 canvas-assets 文件。
  - 复制/粘贴图片元素复用 imagePath，不重复复制。
  - 多元素可引用同一 imagePath。
  - 未来裁切不修改原图，优先保存裁切参数。

## Seqra Task Canvas v1.2 Viewport Controls - 2026-06-26

- 画布缩放：支持 0.4–2.0 范围，工具栏按钮 +/-0.1 步进，显示当前比例（如 100%）。统一使用 Seqra flat glass 图标/文字按钮风格。
- 画布空白拖拽平移：在空白区域拖动画布视野，不改变元素坐标。
- 回到中心：一键重置 scale=1.0, offset=0。
- 适配视图：根据所有元素的 bounding box 计算合适的 scale 和 offset，让所有元素进入视野（scale 限制 0.4–1.2）。
- 元素拖拽/缩放已适配 canvasScale：视觉拖动距离自动除以当前缩放比，保证不同缩放下的操作手感一致。
- 背景修复：画布背景独立于缩放层，缩放/平移时不再出现拼接痕迹。
- 层级逻辑修复：点击、拖动、缩放元素不再自动置顶。zIndex 仅在右键"置于顶层"/"置于底层"或新建/粘贴元素时改变。
- 坐标系统：item.x/y/width/height 始终存储世界坐标（未缩放），屏幕显示 = 世界坐标 × canvasScale + canvasOffset。
- 暂未支持 ⌘ + 滚轮 / 触控板手势缩放，当前通过工具栏按钮控制缩放。
- 不修改 item 坐标存储结构。

## Seqra Task Canvas v1.1 Polish - 2026-06-26

- 画布顶部工具栏优化：显示任务标题 + 日期/模块/负责人简要信息，保持 flat glass 风格。
- 空画布状态优化：无元素时显示居中轻提示"添加文字或图片，整理这个任务的资料与灵感"，并带有添加文字/图片按钮。
- 新增元素右键菜单：复制、置于顶层、置于底层、删除。
  - 复制元素生成新 id，位置偏移 24px，自动选中并置顶。图片复用 imagePath。
- 新增键盘快捷键：
  - Delete：删除选中元素
  - ⌘C：复制元素到画布剪贴板
  - ⌘V：粘贴剪贴板元素（偏移 24px，选中置顶）
  - Esc：退出文字编辑或取消选中
  - ⌘Enter：完成文字编辑
- 文字编辑体验优化：Esc/⌘Enter 完成编辑，文字为空时显示"双击编辑文字"，编辑时才写库。
- 图片丢失保护：图片文件不存在时显示灰色占位块"图片文件不存在"，仍支持选中/拖动/缩放/删除。
- 图片显示逻辑说明：画布显示的图片是复制到 canvas-assets 的副本，删除原始导入图片不影响画布显示。仅 canvas-assets 中副本缺失时显示占位。
- 修复图片缩放闪烁：为图片元素增加 NSImage 缓存，缩放过程中不再重复从磁盘读取图片，避免缩放时 FileManager+NSImage 重复 I/O 导致的视觉闪烁。
- 当前仍不支持：画笔、连线、导出、Windows Tauri、LAN sync、canvas-assets 单文件备份。

## Seqra 1.2.0-dev Task Canvas v1 - 2026-06-26

- 双击任务标题/日期区域进入独立任务画布。
- 画布隐藏左侧边栏，点击「返回排期」后恢复主界面。
- 支持添加文字、编辑文字、添加图片。
- 支持文字/图片拖动、缩放、选中置顶、Delete 删除。
- 图片复制到 `~/Library/Application Support/Seqra/canvas-assets/`。
- 画布内容保存到 SQLite 独立表 `task_canvas_items`。
- 不修改现有任务/模块/用户等表结构。
- 当前限制：canvas-assets 暂不纳入 SQLite 单文件备份；Windows Tauri 暂未实现；LAN sync 暂不同步；暂不支持连线/画笔/导出。
- 开发版 DMG：`安装包/Seqra-1.2.0-dev-arm64.dmg`。

## Task Canvas First Pass - 2026-06-25

- Added a native macOS per-task free canvas without changing the existing planner task/module/user/project/sync tables.
- Development package target: `1.2.0-dev` DMG (`Seqra-1.2.0-dev-arm64.dmg`); Xcode `MARKETING_VERSION` uses `1.2.0` while `AppBrand.version` and package metadata carry the `-dev` suffix.
- Entry: double-click a task card title/date area to open that task's canvas in the main detail area; use `返回排期` to return to the planner.
- New SQLite table: `task_canvas_items`.
  - Columns: `id`, `task_id`, `item_type`, `text_content`, `image_path`, `x`, `y`, `width`, `height`, `z_index`, `rotation`, `created_at`, `updated_at`, `deleted_at`.
  - `item_type` currently supports `text` and `image`.
  - Existing planner schema and task models remain unchanged.
- Repository boundary:
  - `TaskCanvasRepository` defines `loadItems(taskId:)`, `saveItem(_:)`, `updateItems(_:)`, and `deleteItem(id:)`.
  - `SQLiteTaskCanvasRepository` owns all SQLite reads/writes for canvas items.
  - UI does not read or write SQLite directly.
- Asset storage:
  - `CanvasAssetService` copies user-selected images into `~/Library/Application Support/Seqra/canvas-assets/`.
  - SQLite stores the copied local file path only; image blobs are not stored in SQLite.
- UI scope:
  - `TaskCanvasView` supports adding text, editing text by double-clicking, adding images, selecting items, dragging items, resizing items, deleting the selected item with Delete, and restoring saved canvas contents per task.
  - Opening a canvas now switches the root detail experience into a focused full-window canvas view instead of keeping the left planner sidebar visible.
  - Canvas item selection exits any active text editor before selecting another item, brings the clicked item to the front, and uses a combined tap+drag gesture that prevents the canvas background deselect handler from intercepting item taps.
  - Removed the oversized content-shape rectangle from canvas items so hit areas match actual rendered content and do not trap clicks from older or overlapping items.
  - Canvas items no longer render default material cards or borders: images are placed directly, and text only shows an adaptive editing box while the text is being edited.
  - Drag/resize writes are saved only when the gesture ends, not on every frame.
- Task-card note editing fix:
  - Main-board task notes now save when note editing finishes instead of writing through `PlannerStore` on every keystroke.
  - External task refreshes preserve active owner/note drafts, preventing space or IME input from canceling the note editor mid-entry.
- First-pass limitations:
  - No drawing tools, connectors, layer panel, export, LAN sync, account permissions, or Windows Tauri implementation.
- Verification: `./scripts/build-native-mac.sh` passed after the first-pass implementation.

## Seqra 1.1.4 Scroll And Color Picker Polish - 2026-06-25

- The add/edit task note color picker now uses wider, more visible color swatches so pale note colors are legible.
- The right workspace layout keeps header controls and the summary panel fixed; only the task card grid scrolls vertically.
- Version metadata was bumped to `1.1.4` for root package metadata, native Xcode `MARKETING_VERSION`, `AppBrand.version`, and native mac packaging.
- Expected DMG output: `安装包/Seqra-1.1.4-arm64.dmg`.

## Seqra Development Naming Cleanup - 2026-06-25

- Native macOS development naming was cleaned up without changing product behavior, data models, UI layout, or SQLite schema.
- Xcode project path is now `native-mac/Seqra.xcodeproj`.
- Native source folder is now `native-mac/Seqra/`.
- Xcode target/scheme name is now `Seqra`.
- Swift app entry file/type is now `native-mac/Seqra/SeqraApp.swift` / `SeqraApp`.
- Build scripts now build/package `native-mac/Seqra.xcodeproj` with scheme `Seqra`.
- DMG staging copies the built product as `序格.app` so Finder/Applications displays the Chinese product name after install.
- Windows Tauri shell crate entry was renamed from the old Xiaoma development name to `seqra_windows_tauri_lib`.
- Current design preview asset filenames now use `seqra-` prefixes and visible preview branding says `序格`.
- Compatibility names intentionally retained:
  - Native macOS bundle identifier remains `com.local.xiaomaplan.native` to avoid resetting macOS app identity and preferences during upgrade.
  - Legacy support directory/file names remain readable for migration from `~/Library/Application Support/小马排期/` and `xiaoma-planner.sqlite`.
  - Legacy backup prefixes remain restorable.
  - Legacy LAN service/defaults keys remain accepted.
  - Windows localStorage key remains unchanged so existing Windows dev data does not appear empty.

## Priority Quick Popover Material Polish - 2026-06-25

- Main-board task priority quick-change popover now uses `regularMaterial` presentation background to better match the sidebar add-module popover texture.
- The priority quick picker still keeps the same three textless color bars, with unchanged bar width/height and vertical layout.
- Verification: `./scripts/build-native-mac.sh` passed.

## Task Grid Scroll Performance Polish - 2026-06-25

- Task-grid vertical scrolling was optimized without changing business logic, data shape, card layout, or drag-sorting behavior.
- Removed repeated real-time shadows from task-card containers and reusable field pills/select labels in the card grid; cards keep their sticky-note background color and thin border.
- Replaced the parent-level `hoveringDragHandleID` state with local `TaskDragHandle` state so moving across card drag handles does not refresh the full `LazyVGrid`.
- Verification: `./scripts/build-native-mac.sh` passed.

## Native macOS Flat Glass Controls - 2026-06-24

- Active branch for this appearance pass: `codex/mac-flat-glass-controls`.
- Direction comes from memory note `2026-06-24-xiaoma-flat-glass-ui-direction.md`:
  - Use restrained Apple-like flat glass controls, not heavy glassmorphism.
  - Keep the app primarily flat and efficient.
  - Preserve current layout, sidebar structure, task-board density, Chinese labels, and task-card information hierarchy.
  - Do not change data flow and do not touch Windows Tauri behavior in this pass.
- Implemented a reusable SwiftUI flat-glass control layer in `native-mac/Seqra/ContentView.swift`:
  - `PlannerGlass`
  - `FlatGlassControlModifier`
  - `FlatGlassCapsuleModifier`
  - `FlatGlassIconButtonStyle`
  - `FlatGlassTextButtonStyle`
  - `FlatGlassCircleButtonStyle`
- Applied it to interactive controls only:
  - Sidebar module rows, quick-view icons, data tools, period segmented control, date navigation buttons, module add, header return, weekday buttons, `速览 / 默认`, date selector and calendar popover buttons.
  - Task-card action buttons and selectable fields in `native-mac/Seqra/TaskCardView.swift`.
  - Floating add-task button.
- Intentionally did not glassify task cards, summary panels, or the sidebar background; task cards remain soft sticky notes.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
- Packaging:
  - `./scripts/package-native-mac.sh` passed.
  - Final DMG: `安装包/小马排期-1.1.2-arm64.dmg` (historical artifact from before the Seqra rename).
  - `hdiutil verify` reported the DMG checksum is valid.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returned empty after packaging.
- Follow-up form polish from screenshot feedback:
  - Add/edit task date fields now use the same 40pt control height as the other fields.
  - Date fields and owner fields no longer carry the extra gray overlay, so they align visually with the module/status/color select fields.
  - Add task bottom button now reads `添加排期` without the plus icon.
  - Edit task bottom button now reads `确认修改` without the checkmark icon; the confirmation alert uses the same wording.
  - Task-card owner editing no longer gets immediately canceled by the card tap gesture, so the owner field can be typed into.
  - Owner-field focus now uses only light brightening and a subtle accent stroke instead of a strong blue highlight.
  - Floating add button no longer draws the inner white highlight ring.
  - Add/edit sheet animation is preserved; repeated `regularMaterial` usage was replaced with static light glass fills to reduce presentation-time compositing work.
  - Repeated form-control and task-card shadows were reduced to lower GPU overdraw while keeping the flat-glass feel.
- Latest follow-up flat-glass consistency pass:
  - Task-card owner field default state now uses the same flat-glass surface as module/status/color fields; focus only adds a slight brighten and weak accent stroke.
  - Shared `fieldPill` default stroke was softened so text inputs and selectable labels use the same baseline material.
  - Priority/module/status/note-color popover rows now share one flat-glass row surface.
  - Priority popover uses compact swatches instead of oversized color bars, matching the other pickers more closely.
- Latest focus and popover correction:
  - Added shared `dismissTextInputFocus()` for macOS first-responder cleanup.
  - Any non-input click path in task cards, add task, and edit task now dismisses active text input.
  - Task-card owner editing persists before exiting; blank owner still normalizes to `我` through existing save behavior.
  - Date/select popovers and action buttons clear text focus before continuing.
  - Priority/select popover swatches no longer draw dark outlines.
  - Priority select popovers are narrower and center their short labels.
- Latest native popover and segmented motion polish:
  - Add/edit date, priority, module, status, and note-color popovers no longer set custom presentation backgrounds; they now rely on the same native popover rendering path as sidebar add-module.
  - Calendar day cells use light strokes instead of dark outlines.
  - `速览 / 默认` density toggle uses matched-geometry sliding highlight animation.
  - Sidebar `周期视图` segmented control uses matched-geometry sliding highlight animation, including jumps across multiple segments.
- Latest main-board priority and density animation polish:
  - Main-board task priority quick picker now uses a compact native popover panel with title and small swatch rows instead of oversized color bars.
  - `速览 / 默认` density toggle now uses a fixed-track spring slider so the blue highlight moves independently from the text layer.
- Latest sidebar popover and sliding-selection polish:
  - Sidebar add-module popover title was removed; the input placeholder is now `新增模块名称`, and the input's right edge aligns with the add button.
  - Main-board priority quick picker is back to three textless color bars, but still uses the same native popover rendering path as sidebar add-module.
  - Sidebar quick-view buttons, sidebar module filters, sidebar period view, header week strip, and `速览 / 默认` all use the same spring-based sliding selection behavior.
  - Horizontal selectors use fixed-track sliders so the blue block glides on cross-segment clicks instead of rebuilding each selected button background.
- Latest verification:
  - `./scripts/build-native-mac.sh` passed after the latest sidebar popover and sliding-selection polish.
- Remaining before merge:
  - Visually inspect the running app after the latest DMG install.

## Seqra 1.1.3 Product Rename And Icon Update - 2026-06-25

- Product rename target:
  - Chinese name: `序格`
  - English name: `Seqra`
  - Positioning: lightweight local work scheduling board.
- Branding implementation:
  - Added `native-mac/Seqra/AppBrand.swift` for centralized names, version, data directory names, and server compatibility constants.
  - Native app display name is `序格`; app bundle/product output is `Seqra.app`.
  - Sidebar brand text is `序格`; sidebar icon now uses the same Seqra source image as the app icon.
  - Version is `1.1.3` in root package metadata, native Xcode `MARKETING_VERSION`, and package script.
- Icon implementation:
  - Source PNG: `/Users/monarch/Downloads/排期图标待转矢量图.png`
  - Workspace source copy: `build/seqra-icon-source.png`
  - Asset catalog: `native-mac/Seqra/Assets.xcassets/AppIcon.appiconset`
  - Sidebar asset: `native-mac/Seqra/Assets.xcassets/SidebarIcon.imageset`
  - `iconutil` still reports `Invalid Iconset` on this machine, so the authoritative `.icns` verification is Xcode's generated `Seqra.app/Contents/Resources/AppIcon.icns`.
- Data migration:
  - New support directory: `~/Library/Application Support/Seqra/`
  - Legacy support directory: `~/Library/Application Support/小马排期/`
  - Startup migration copies the old directory to the new directory only if the new directory does not already exist.
  - The old directory is not deleted.
  - `xiaoma-planner.sqlite`, `-wal`, and `-shm` are copied to `seqra.sqlite`, `seqra.sqlite-wal`, and `seqra.sqlite-shm` when present.
  - Existing `backups/` and `native-planner.json` are carried over.
  - New backup files use `seqra-` prefixes; old `xiaoma-planner-` backup files are still listed and restorable.
- Compatibility decisions:
  - Native macOS bundle identifier remains `com.local.xiaomaplan.native` to avoid macOS treating this as a separate app identity during upgrade.
  - Mac server connection accepts both `seqra-lan-server` and the legacy `xiaoma-planner-lan-server` service names.
  - Windows localStorage key remains `xiaoma-planner.windows.local-data.v1` to avoid making existing Windows dev data look empty.

## Native macOS 1.1.2 Focus Polish - 2026-06-23

- Bumped native macOS version metadata and packaging script to `1.1.2`.
- Fixed startup focus behavior on default task cards:
  - The `负责人` field now renders as a non-editing display pill until the user clicks it.
  - Clicking `负责人` switches that field into a TextField and focuses it.
  - Submitting, clicking outside, or receiving updated task data exits owner editing mode.
  - This prevents macOS from automatically selecting the first card's owner text when the app opens.
- This pass does not change SQLite schema, PlannerStore data flow, JSON import/export, Windows Tauri code, or task data.

## Windows Tauri App Start - 2026-06-23

- Active branch for this work: `feature/windows-tauri-app`.
- Product direction comes from memory note `2026-06-23-xiaoma-windows-tauri-decision.md`:
  - Windows client uses Tauri 2.x, not WinUI 3.
  - UI should closely preserve the current macOS visual language and interactions, not return to the retired Electron look and not become overly Windows-native.
  - Data access must keep the Repository boundary; UI must not directly read/write SQLite or JSON.
  - LAN sync, account system, and multi-user permissions remain out of scope unless a later phase explicitly reopens them.
- Added independent `windows-tauri/` project:
  - React + TypeScript + Vite frontend.
  - Tauri 2.x Rust shell under `windows-tauri/src-tauri/`.
  - Static first-pass UI covering sidebar, period switch, quick views, search, modules, week header, `速览 / 默认`, summary, task grid, default-card actions, and floating add button.
  - Frontend repository interface lives in `windows-tauri/src/repositories/plannerRepository.ts`; browser dev falls back to mock data, Tauri runtime calls `load_planner_data`.
  - Rust currently exposes a mock `load_planner_data` command and carries the macOS SQLite schema in `windows-tauri/src-tauri/src/schema.rs` for the next repository implementation step.
- Dependency state:
  - `npm install` completed inside `windows-tauri/` and generated `windows-tauri/package-lock.json`.
  - Current frontend/Tauri npm line: `vite@8.0.16`, `@vitejs/plugin-react@6.0.2`, `@tauri-apps/api@2.11.1`, `@tauri-apps/cli@2.11.3`, explicit `esbuild@0.28.1`.
  - `npm install` / `npm audit` currently report 0 vulnerabilities.
  - `npm run build` passed for the React/Vite frontend.
  - `cargo check` and Windows installer packaging could not run on this machine because `cargo` is not installed in PATH.
  - This machine is Apple Silicon macOS and the local Tauri CLI only exposes macOS bundle types (`app`, `dmg`) here, not Windows `nsis`/`msi`.
  - Local Vite page returned `HTTP/1.1 200 OK` at `http://127.0.0.1:1420/`; the dev server was stopped afterward.
- Windows dev packaging state:
  - Version has been changed to `1.1.1-dev` in `windows-tauri/package.json`, `windows-tauri/src-tauri/Cargo.toml`, and `windows-tauri/src-tauri/tauri.conf.json`.
  - Added `windows-tauri/scripts/package-windows.ps1`.
  - On a Windows machine with Node.js and Rust installed, run `npm run dist:win` from repo root or `npm run dist:win` inside `windows-tauri/`.
  - The script runs Tauri build and copies generated `.exe` / `.msi` installers into root `安装包/` as `小马排期-1.1.1-dev-windows-installer.exe` and/or `小马排期-1.1.1-dev-windows-msi.msi`.
- Root npm scripts:
  - `npm run win:dev`
  - `npm run win:web:build`
  - `npm run win:build`
  - `npm run dist:win` (Windows host)
  - `npm run dist:win:mac-cross` (macOS cross-build host with Rust, Homebrew, NSIS, LLVM, and cargo-xwin installed)
- Next Windows Tauri steps:
  1. Replace the localStorage bridge with a `rusqlite` repository that opens `%APPDATA%/小马排期/xiaoma-planner.sqlite`.
  2. Add JSON import/export compatibility using the existing `PlannerData` shape.
  3. Add backup/restore UI and validation hooks.
  4. Rebuild the Windows dev installer after each functional pass and copy it into `安装包/`.

## Windows Tauri Local Functionality Pass - 2026-06-23

- The first installable Tauri build was too static. This pass makes the Windows UI functional enough for local daily testing.
- Data persistence now uses `windows-tauri/src/repositories/plannerRepository.ts` with Tauri WebView `localStorage`:
  - It seeds from `mockPlannerRepository` only on first launch or invalid saved data.
  - It saves every committed UI change.
  - This is intentionally a bridge until the Rust/SQLite repository replaces it.
- Implemented user-facing interactions in `windows-tauri/src/App.tsx`:
  - Task create/edit dialog.
  - Soft delete to trash.
  - Restore and permanent delete from trash.
  - Module add/rename/delete, with deleted-module tasks moved to `其他`.
  - Search across title/module/owner/status/note.
  - Selected date, today, previous/next period, week buttons.
  - Week/month/quarter/all view filtering.
  - `速览` right-click edit/restore.
  - `默认` edit/delete/restore/permanent-delete and up/down ordering controls.
  - Drag-over-card ordering for visible tasks.
- Updated CSS for the functional controls, modal, empty state, module actions, date input, swatches, and card actions.
- Verification:
  - `npm run build` passed in `windows-tauri/`.
- Packaging:
  - `npm run dist:win:mac-cross` passed after the functional pass.
  - Final Windows dev installer: `安装包/小马排期-1.1.1-dev-windows-installer.exe`.
  - Size on disk: about 1.9 MB.
  - `file` result: `PE32 executable (GUI) Intel 80386, for MS Windows, Nullsoft Installer self-extracting archive`.
- Remaining Windows Tauri gaps:
  - Replace localStorage with Rust SQLite repository.
  - Add import/export and backup/restore UI.
  - Rebuild the Windows dev installer after each follow-up functional pass and copy it into `安装包/`.

## Latest Native UI Fix - 2026-06-22

- Temporarily hid the sidebar LAN server settings UI because server deployment is paused. The underlying server connection service remains in code for future phases.
- Moved `速览 / 默认` back into a right-side header control group beside `指定日期`, with a 12pt gap, instead of centering it between week buttons and date selection.
- Polished task overview interactions after the density-switch pass:
  - Enlarged effective hit areas for header controls, sidebar controls, data-tool buttons, module add, and the floating add button so clicks do not have to land exactly on text or icons.
  - Centered `速览 / 默认` between the week strip and date selector with equal flexible spacing.
  - Raised week day buttons to the same height as the density switch and date selector.
  - Changed the card drag handle from always-visible to hover-visible while preserving the top-edge drag zone and reorder behavior.
  - Narrowed the drag handle hit area to a small centered top zone to avoid conflicts with compact-card edit/delete buttons.
  - Removed always-visible edit/delete actions from compact overview cards; `速览` cards now use right-click context menu actions for edit/delete, and restore/permanent-delete in trash.
  - Fixed compact-card date positioning so dates stay in a consistent row above module/owner/status pills instead of following title wrapping.
- Added task-card density switching:
  - Main header now has a `速览 / 默认` segmented control aligned to the surrounding header controls.
  - `默认` keeps the existing full task-card editing layout.
  - `速览` uses `CompactTaskCardView` to show smaller sticky-note cards with title, date range, priority strip, module, owner, status, and note preview.
  - `速览` intentionally does not show the note-color field; color remains part of the full/default card.
  - Compact grid uses a smaller adaptive minimum width so weeks with more than six tasks can be scanned more easily in the default window.
- Restored task-card drag sorting after the card/layout refactors had dropped the drag gesture:
  - `ContentView.taskGrid` now adds a top-edge drag handle to each task card.
  - `TaskReorderDropDelegate` reorders the currently visible task list as the dragged card enters another card.
  - `PlannerStore.reorderTasks(visibleTasks:dragging:target:)` updates task `order` values and saves through the active `PlannerRepository`, so SQLite `sort_order` persists the new order.
  - `visibleTasks(...)` now sorts by `order` before date for all modes, including `全览`; default order remains date-like because `normalizeOrder()` initializes order from start date.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returned empty.

## Latest Data Layer Pass - 2026-06-18

- Phase 1 SQLite storage has been merged into `main`:
  - `before-sqlite-storage-merge -> 260273f`
  - `phase1-sqlite-storage-ready -> 255bed1`
  - `phase1-sqlite-storage-merged -> 0859242`
- Phase 2 first small step was on branch `phase2/sqlite-backup` (merged).
- Added local SQLite backup protection:
  - New service: `native-mac/Seqra/Data/SQLiteBackupService.swift`.
  - Current backup directory: `~/Library/Application Support/Seqra/backups/`; legacy backups from `~/Library/Application Support/小马排期/backups/` remain discoverable after migration.
  - Automatic backups run after SQLite initialization and startup migration succeed.
  - Automatic backup filename: `xiaoma-planner-yyyyMMdd-HHmmss.sqlite`.
  - Manual backup method is reserved as `SQLiteBackupService.createManualBackup()`.
  - Manual backup filename: `xiaoma-planner-manual-yyyyMMdd-HHmmss.sqlite`.
  - Automatic and manual backups share retention and keep the newest 14 matching backup files.
- Backup implementation details:
  - Uses SQLite's official `sqlite3_backup_init / sqlite3_backup_step / sqlite3_backup_finish` API.
  - Does not directly copy the live `.sqlite` file, so it avoids inconsistent `.sqlite` / `.sqlite-wal` / `.sqlite-shm` copies.
  - Cleanup only scans the backups directory and only removes files matching the expected backup name patterns.
  - If the main SQLite file does not exist, backup returns `skippedDatabaseMissing` and app startup continues.
- Fallback behavior:
  - If SQLite initialization or migration fails, app still falls back to `LegacyJSONPlannerRepository`.
  - Fallback logs now include the backups directory path.
  - The app does not automatically restore or overwrite SQLite from a backup; choose-backup restore is reserved for a later phase.
- Future sync work must still go through `PlannerRepository` or repository-level extensions; do not make UI read/write SQLite or JSON directly.

## Phase 2 Step 2 - Backup Validation And Pre-Restore Protection - 2026-06-18

- Was on branch: `deepseek-backend` (merged).
- Added backup validation capability:
  - `SQLiteBackupService.validateBackup(at:) -> BackupValidationResult`
  - Uses SQLite URI read-only immutable mode: `file:/path?mode=ro&immutable=1`
  - Checks: file existence, .sqlite extension, location inside backups directory, SQLite read-only open, PRAGMA integrity_check, required tables (tasks/modules/users/projects/sync_state), and row counts.
  - Returns `BackupValidationStatus` (valid / fileNotFound / notSqliteExtension / outsideBackupsDirectory / cannotOpenReadOnly / integrityCheckFailed / missingRequiredTables / queryFailed) with taskCount, moduleCount, and clear message.
  - Validation failures do NOT delete backup files.
  - No automatic validation at app startup — methods are provided for future UI to call on demand.
- Added pre-restore protection:
  - `SQLiteBackupService.createPreRestoreBackup() throws -> BackupResult`
  - Creates a safety backup of the current main database before a potential restore operation.
  - Filename: `xiaoma-planner-before-restore-yyyyMMdd-HHmmss.sqlite`
  - Uses SQLite backup API, same as automatic/manual backups.
  - Does NOT restore or overwrite the main database — this only creates a backup.
  - Included in unified pruneBackups retention policy.
- Added backup listing:
  - `SQLiteBackupService.listBackups() -> [BackupInfo]`
  - Scans only the backups directory.
  - Identifies backup kind by filename prefix: automatic, manual, beforeRestore, unknown.
  - BackupInfo includes: url, fileName, createdAt, fileSize, kind.
- Updated retention:
  - `pruneBackups(keepLatest:)` now uses `listBackupFilesRaw()` which recognizes all four backup kinds.
  - Before-restore backups are included in the unified 14-backup retention policy.
  - Delete logic only acts on files inside the backups directory matching naming rules.
- New types:
  - `BackupKind` (automatic / manual / beforeRestore / unknown)
  - `BackupInfo` (url, fileName, createdAt, fileSize, kind)
  - `BackupValidationStatus` (valid / fileNotFound / notSqliteExtension / outsideBackupsDirectory / cannotOpenReadOnly / integrityCheckFailed / missingRequiredTables / queryFailed)
  - `BackupValidationResult` (status, backupURL, taskCount, moduleCount, message) with static factory methods for each failure case.
- Current limitations (intentional):
  - No backup restore.
  - No automatic overwrite of current SQLite main database.
  - No UI for validation, pre-restore backup, or backup listing.
  - No PlannerStore changes.
  - No changes to existing app pages or layout.
  - No LAN sync, account system, or multi-user permissions.
  - Future restore feature must call `createPreRestoreBackup()` before overwriting the main database.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - Real backup validation: integrity_check=ok, 5 required tables present, tasks=7, modules=5.
  - Invalid .sqlite file test: fails gracefully with `file is not a database`.
  - Read-only URI mode and immutable mode both work correctly.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returned empty after build.

## Phase 2 Step 3 - Restore Core Workflow - 2026-06-18

- Was on branch: `phase2/sqlite-restore-core` (merged).
- Added manual restore core workflow — no UI, no auto-restore:
  - `SQLiteBackupService.restoreFromBackup(at:) -> RestoreResult`
  - Strict 6-step flow:
    1. Validate target backup via `validateBackup(at:)` (read-only, immutable).
    2. Create pre-restore safety backup via `createPreRestoreBackup()`.
    3. Close current SQLite connection.
    4. Replace main database file: clean old WAL/SHM, delete old main DB, copy validated backup.
    5. Reopen SQLite database.
    6. Validate restored database (integrity_check, required tables, row counts).
  - If any step fails, the method stops immediately and returns a descriptive `RestoreResult`.
  - Backup directory is never modified by restore operations.
- New types:
  - `RestoreStatus` (restored / validationFailed / preRestoreBackupFailed / closeFailed / replaceFailed / reopenFailed / restoredDatabaseInvalid)
  - `RestoreResult` (status, restoredFromURL, preRestoreBackupURL, taskCount, moduleCount, message)
- WAL/SHM handling:
  - Before replacing the main DB file, old `-wal` and `-shm` files alongside it are deleted.
  - This prevents stale WAL data from contaminating the restored database.
- Safety guarantees:
  - Restore only inside `SQLiteBackupService` — no new files needed.
  - Pre-restore backup is mandatory — cannot be skipped.
  - Failed restore returns a clear status and message; no silent failure.
  - Backups directory files are never deleted during restore.
- Current limitations (intentional):
  - No UI for restore.
  - No auto-restore at app startup.
  - No PlannerStore changes.
  - No old JSON deletion.
  - No LAN sync, account system, or multi-user.
  - Future UI restore must call `restoreFromBackup(at:)`.

## Phase 3 Step 1 - LAN Server Skeleton - 2026-06-18

- Was on branch: `phase3/lan-server-skeleton` (merged).
- Added a lightweight LAN server skeleton for future multi-user collaboration:
  - New directory: `server/`
  - Tech stack: Node.js + Express + better-sqlite3
  - Server listens on `0.0.0.0:3100` (configurable via `PORT` env).
  - No login, no user accounts, no sync — pure skeleton.
- Server structure:
  - `server/package.json` — dependencies and scripts (`npm start`, `npm run dev`)
  - `server/src/index.js` — Express app entry point
  - `server/src/config.js` — port, host, DB path, service name
  - `server/src/db.js` — SQLite initialization with `server_meta` table
  - `server/src/routes/health.js` — `/health` and `/version` endpoints
  - `server/src/middleware/errorHandler.js` — JSON error responses
  - `server/data/` — SQLite database storage
  - `server/README.md` — setup, Windows firewall, LAN access instructions
- Server database: `server/data/xiaoma-planner-server.sqlite`
  - `server_meta` table with keys: `schema_version`, `server_id`, `created_at`
  - Auto-initialized on first startup with UUID server ID
- API endpoints:
  - `GET /health` — service status, version, server ID, schema version
  - `GET /version` — service name, version, API version
- Current limitations (intentional):
  - No task sync with Mac App.
  - No PlannerStore or SQLitePlannerRepository changes.
  - No authentication or user management.
  - No Windows client.
  - Does not affect Mac App build or packaging.
- Verification:
  - `npm install` succeeded.
  - `npm run dev` / `npm start` start the server.
  - `/health` returns correct JSON with serverId and schemaVersion.
  - `/version` returns correct JSON.
  - `server/data/xiaoma-planner-server.sqlite` created with `server_meta`.
  - `./scripts/build-native-mac.sh` still passes.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returns empty.

## Phase 3 Step 2 - Server Database Schema - 2026-06-18

- Was on branch: `phase3/server-schema` (merged).
- Added full service-side database schema for future multi-user collaboration:
  - New file: `server/src/schema.js` — schema definitions separated from connection logic.
  - Updated: `server/src/db.js` — delegates to `initializeSchema(db)`.
- Schema version upgraded from 1 to 2 (idempotent).
- New tables:
  - `users` — id, display_name, role (member/admin/owner), password_hash (reserved), is_active
  - `projects` — id, name, description, status, created_by
  - `project_members` — project_id, user_id, role
  - `modules` — id, name (unique), sort_order
  - `tasks` — fields mirror Mac local tasks table for future sync
  - `sync_events` — id, entity_type, entity_id, operation, user_id, device_id, payload_json (reserved for sync log)
  - `devices` — id, user_id, device_name, platform, last_seen_at (reserved for device registration)
- Indexes:
  - tasks: owner_id, project_id, dates, updated_at, deleted_at, sync_status
  - sync_events: entity, created_at, user_device
  - project_members: user_id
  - devices: user_id
- Default seed data (idempotent, ON CONFLICT DO NOTHING):
  - User: local_user / 我 / owner
  - Modules: 内容生产, 客户交付, 运营管理, 效率工具, 其他
  - server_meta: schema_version=2, server_id=<UUID>, created_at
- Current limitations:
  - No login, no user management APIs.
  - No sync APIs.
  - No Mac App changes.
  - No Windows client.
- Verification:
  - `npm install` → `npm run dev` starts successfully.
  - All 8 tables created: devices, modules, project_members, projects, server_meta, sync_events, tasks, users.
  - server_meta: schema_version=2, server_id preserved across restarts.
  - Default user (local_user/我/owner) and 5 modules present.
  - 8 indexes on tasks confirmed.
  - `/health` and `/version` return correct responses.
  - Idempotent restart: data not duplicated.
  - `./scripts/build-native-mac.sh` passes.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returns empty.

## Phase 3 Step 3 - Server Read-Only API - 2026-06-18

- Was on branch: `phase3/server-readonly-api` (merged).
- Added read-only API endpoints for future Mac App connectivity:
  - `server/src/routes/api.js` — all API endpoints in one router
  - `server/src/index.js` — mounts apiRoutes
  - `server/src/middleware/errorHandler.js` — updated with `{code, message}` error format
- New endpoints:
  - `GET /api/v1/bootstrap` — server metadata + counts + defaults
  - `GET /api/v1/users` — user list (no password_hash)
  - `GET /api/v1/modules` — module list (by sort_order)
  - `GET /api/v1/projects` — project list (by updated_at desc)
  - `GET /api/v1/tasks` — task list with query filters
- Task query parameters:
  - `includeDeleted=1` — include soft-deleted tasks
  - `ownerId=<id>` — filter by owner
  - `projectId=<id>` — filter by project
  - `updatedSince=<ISO>` — filter by update time
- Security:
  - All SQL uses parameterized queries (no string concatenation).
  - password_hash never returned in responses.
  - Invalid query parameters return 400 with `INVALID_QUERY_PARAM`.
  - Server errors return 500 with `INTERNAL_ERROR` code.
  - No login, no auth — but endpoint structure supports future auth middleware.
- Response format: `{ok, data}` for objects, `{ok, data, count}` for lists, `{ok:false, error:{code,message}}` for errors.
- No POST/PUT/DELETE, no sync push/pull, no Mac App changes.
- Verification:
  - All 5 API endpoints return correct data.
  - `/api/v1/users` does not include password_hash.
  - `updatedSince=not-a-date` returns 400.
  - `/health` and `/version` still work.
  - `./scripts/build-native-mac.sh` passes.

## Phase 3 Step 4 - App Server Connection - 2026-06-18

- Was on branch: `phase3/app-server-connection` (merged).
- Added server connection layer to the Mac App:
  - `ServerConnectionService` — health check, bootstrap fetch, URL validation
  - `ServerConnectionModels` — ServerConnectionStatus, ServerHealthResult, ServerBootstrapResult
  - Minimal sidebar UI: server URL input + test connection button
- Server address stored in `UserDefaults` under key `xiaomaPlanner.serverBaseURL`.
  - No SQLite, no JSON, no PlannerRepository changes.
- Health check: `GET {baseURL}/health` → validates `ok==true`, `service=="xiaoma-planner-lan-server"`
- Bootstrap: `GET {baseURL}/api/v1/bootstrap` → serverId, schemaVersion, apiVersion, currentUserId, counts
- Connection timeout: 5 seconds.
- Statuses: notConfigured / reachable / unreachable / invalidURL / incompatible
- Current limitations:
  - No task sync (no push/pull of tasks between app and server).
  - No login or authentication.
  - No POST/PUT/DELETE operations.
  - No local data modified by server responses.
  - Legacy JSON import/export unaffected.
- Verification:
  - `./scripts/build-native-mac.sh` passes.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returns empty.

## Phase 3 Step 5 - Win Server Deployment Docs - 2026-06-18

- Was on branch: `phase3/win-server-deploy-docs` (merged).
- Added Windows server deployment documentation and helper scripts:
  - `server/README.md` — Windows deployment guide (install Node.js, npm install, start, firewall)
  - `server/scripts/check-health.js` — health check script (configurable via SERVER_URL env)
  - `server/scripts/start-server.ps1` — PowerShell start helper
- Target host: `10.100.11.86`
- Recommended directory: `D:\帝王洁具（品牌部）\xiaoma-planner-server\`
- Firewall: `New-NetFirewallRule` for port 3100
- Security emphasized: SQLite only writable by Node service; no shared-dir access; no passwords in files
- No Mac App changes, no sync, no login
- Verification:
  - `node scripts/check-health.js` passes locally (127.0.0.1:3100)
  - `SERVER_URL=http://10.100.11.86:3100 node scripts/check-health.js` fails (server not deployed on Win host yet)
  - `./scripts/build-native-mac.sh` passes

## Current Packaging

- Latest DMG: `安装包/小马排期-1.1.1-arm64.dmg` (built before Phase 3, still current since Phase 3 added no UI/code changes requiring repackage).
- Build: `./scripts/build-native-mac.sh`
- Package: `./scripts/package-native-mac.sh`
- Build cleanup removes `.app` bundles automatically.
- `.gitignore` excludes `node_modules/`, `native-mac/build/`, `安装包/`, `server/data/*.sqlite*`.

## Design Documents

| 文档 | 内容 |
|------|------|
| `docs/SYNC_DESIGN.md` | 同步策略设计：字段映射、冲突规则、状态流转 |
| `docs/server-security.md` | 服务端安全设计：token 鉴权、防火墙、SQLite 保护 |
| `docs/backup-restore.md` | 备份恢复 UI 计划 |
| `docs/legacy-electron-and-widget.md` | Electron/WidgetKit 历史归档 |

## Next Steps

1. **Win 主机部署 server** — 将 server 目录复制到 `10.100.11.86`，按 `server/README.md` 步骤启动。
2. **服务端认证** — 在写 POST/PUT/DELETE API 前实施 token 鉴权（见 `docs/server-security.md`）。
3. **同步写入 API** — 确认 `docs/SYNC_DESIGN.md` 后实现 tasks CRUD 端点。
4. **Mac App SyncService** — 独立于 PlannerStore 的同步服务 + 手动同步按钮。
5. **备份恢复 UI** — 备份列表、校验按钮、恢复确认（见 `docs/backup-restore.md`）。
6. **DMG 重新打包** — 下次代码变更后重新打 `1.1.2+` DMG。

---

## 1.4.0 会话新增/修改文件索引

### Server (新增/修改)
| 文件 | 说明 |
|------|------|
| `server/src/routes/api.js` | 扩展 POST/PUT/DELETE tasks & modules |
| `server/src/routes/pairing.js` | **新建** 配对码生成/验证 + 设备 CRUD |
| `server/src/routes/sync.js` | **新建** 同步 push/changes/status |
| `server/src/index.js` | 注册 pairing + sync 路由 |

### Mac App — 数据/网络层 (修改)
| 文件 | 说明 |
|------|------|
| `native-mac/Seqra/PlannerModels.swift` | PlannerTask +4 sync 字段 |
| `native-mac/Seqra/Data/DatabaseModels.swift` | +ServerTaskDTO/ServerDeviceDTO 等 DTO + 映射 |
| `native-mac/Seqra/Data/PlannerRepository.swift` | +loadTasksChangedSince 协议方法 |
| `native-mac/Seqra/Data/SQLitePlannerRepository.swift` | loadTasks 读取 sync 字段 |
| `native-mac/Seqra/PlannerStore.swift` | 写操作自动 stamp (version + updatedAt) |
| `native-mac/Seqra/Data/ServerConnectionService.swift` | +fetchTasks/pushTasks/generatePairing 等 10+ 方法 |

### Mac App — UI (修改)
| 文件 | 说明 |
|------|------|
| `native-mac/Seqra/SettingsView.swift` | 新增「手机同步」面板，含网络检测/服务器管理/QR 弹窗/设备管理/同步按钮 |

### Mac App — 版本/构建 (修改)
| 文件 | 说明 |
|------|------|
| `native-mac/Seqra/AppBrand.swift` | version → 1.4.0 |
| `package.json` | version → 1.4.0 |
| `scripts/package-native-mac.sh` | VERSION → 1.4.0 |
| `CHANGELOG.md` | 1.4.0 条目 |

### iOS (新建)
| 文件 | 说明 |
|------|------|
| `ios/Seqra-iOS/Seqra-iOS.xcodeproj/` | Xcode 工程 (iOS 26.5, SwiftUI) |
| `ios/Seqra-iOS/Seqra-iOS/SeqraApp.swift` | App 入口 |
| `ios/Seqra-iOS/Seqra-iOS/ContentView.swift` | Dashboard + 任务列表 |
| `ios/Seqra-iOS/Seqra-iOS/Models/TaskModels.swift` | TaskItem 模型 + MockData |
| `ios/Seqra-iOS/Seqra-iOS/Assets.xcassets/` | AppIcon (1024x1024 从 macOS 版复制) |

### 构建物
| 文件 | 说明 |
|------|------|
| `安装包/Seqra-1.4.0-arm64.dmg` | macOS 交付包，hdiutil verify VALID |
