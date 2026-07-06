# Changelog

## Seqra iOS Detail Polish and Local Impeccable Scripts - 2026-07-01

- Installed the local `impeccable` skill payload into `.agents/skills/impeccable/` so project-local commands such as `node .agents/skills/impeccable/scripts/context.mjs` now run without missing-directory errors.
- Tightened the iOS board and todo top control spacing by reducing the fixed header block height and bottom padding, bringing the first task cards closer to the filter controls while keeping both screens aligned.
- Swapped iOS board/todo trailing swipe action order so delete is the outermost right-side action and edit sits closer to the card content.
- Replaced the custom blue editor save pill with the native bordered toolbar button style to avoid the irregular blue button nested inside the glass toolbar background.
- Changed the task editor card-color selector from an uneven adaptive row to a stable two-row, three-column color grid.
- Unified the Settings `外观设置`, `通知设置`, and `关于我们` right-side value pills to use the same minimum width, height, typography, and muted capsule surface.
- Removed the remaining custom right chevrons from iOS Settings navigation rows so the `回收站`, `通知设置`, and `关于我们` value pills align to the same right edge as the sync action pills.
- Fixed the Xcode 26 Swift concurrency warning around `SyncService.pendingTasks(from:)` calling `needsPush(_:)` by explicitly marking both helpers `@MainActor`, matching their SwiftData `TaskItem` access pattern.
- Unified the iOS task editor choice controls: priority, progress, and card color now all use full-width capsule buttons. Card color capsules keep the original frosted card colors and show the desktop color names.
- Changed editor date rows to display fixed Chinese-friendly `yyyy-MM-dd` text while retaining the compact `DatePicker` tap target.
- Removed the remaining blue tint from the editor save action by replacing it with a neutral flatglass-style capsule.
- Reworked editor date rows to use a tappable `yyyy-MM-dd` capsule that opens a dedicated graphical date picker sheet, removing the previous translucent overlay that caused ghosted text and unreliable taps.
- Replaced the editor module `Picker` with a compact gray option capsule matching the date pill style.
- Returned the editor `保存` toolbar item to a plain text action aligned with `取消`, removing the custom white capsule that could over-brighten the toolbar area.
- Matched the todo sort button icon to the board sort button, and changed Settings appearance selection from a `Picker` menu to compact button options to reduce excessive menu width.
- Replaced the remaining SwiftUI system `Menu` controls for board/todo sorting, board completion filtering, Settings appearance selection, and editor module selection with a custom compact popover. The popover width is now calculated from the longest option text and centers each option, removing the large blank space on the right side of the previous system menu panels.
- Verification: project-local `impeccable` context script runs successfully and the detector reports no findings for `ios/Seqra-iOS/Seqra-iOS`; `git diff --check` passed for the iOS/docs files. Signed device Debug builds succeeded, the latest build was installed to iPhone `卤鸡爪`, and `com.local.Seqra-iOS` launched successfully with `devicectl`.

## Seqra iOS Task Detail and Board Filter UX - 2026-07-01

- Added a board completion filter with `未完成` and `已完成`; the board defaults to unfinished tasks so completed weekly tasks do not visually dominate current work.
- Moved the board completion filter out of the top period-control stack and into the `周期任务` section header as a compact flatglass menu pill, keeping period navigation and completion filtering visually separate.
- Restored note snippets on iOS todo cards so deadline-grouped tasks still show immediate context.
- Added a task detail sheet opened by tapping a board or todo card. The detail view shows title, module, owner, start date, due date, priority, textual progress/status, and note content without percentage/progress-bar presentation.
- Added detail actions for editing and marking a task complete; marking complete updates sync metadata so the change can be pushed to desktop.
- Reworked the iOS task editor from a default `Form` into a flatglass-style custom editor with grouped panels for task info, date range, priority, textual progress/status, card color, and note content.
- Updated card swipe actions so edit appears before delete and uses clearer blue/red action styling.
- Refined the todo screen back to unfinished work only. Completed tasks no longer enter deadline groups such as `已逾期`; the todo filter now switches within unfinished states instead of exposing `已完成`.
- Locked the board and todo top control containers to the same height so switching tabs no longer causes an obvious header-size jump even though the control counts differ.
- Verification: generic iOS Debug build with `CODE_SIGNING_ALLOWED=NO` succeeded. After the iPhone was reconnected, signed device Debug build succeeded, the app was installed to iPhone `卤鸡爪`, and `com.local.Seqra-iOS` launched successfully with `devicectl`.

## Seqra iOS Week Range and Settings Layout Fix - 2026-07-01

- Changed iOS board period logic to match the macOS planner calendar: weeks now start on Monday and end on Sunday.
- Changed iOS board filtering from due-date-only containment to desktop-style range overlap: a task is visible when its `startDate...dueDate` overlaps the selected week/month/quarter/all range.
- Added a shared iOS planner calendar for period labels, week range labels, and stable date sorting so displayed date ranges align with desktop.
- Cleaned up the iOS Settings list below the top connection card: action, navigation, static, and picker rows now share the same icon column, icon/text spacing, row vertical padding, and right-side affordance style.
- Replaced plain chevrons on sync actions with compact tinted action pills, and hid the system `NavigationLink` chrome behind custom rows to avoid duplicate right-side arrows.

## Seqra iOS Display Name - 2026-07-01

- Changed the iOS generated Info.plist display name so the installed app shows `序格` instead of `Seqra iOS` on the device.
- Updated the in-app Settings `关于我们` row and About screen title to use `序格`.
- Kept the iOS bundle identifier and Xcode target/product name unchanged, so existing pairing, install commands, and build artifact paths are not disrupted.
- Verification: Debug build for iPhone `卤鸡爪` succeeded; the built `Info.plist` reports `CFBundleDisplayName = 序格`; the app was installed and launched with bundle id `com.local.Seqra-iOS`.

## Seqra iOS Settings Pages and Recycle Bin - 2026-07-01

- Added real iOS settings subpages for `回收站`, `通知设置`, and `关于我们`, replacing previous static placeholder rows.
- Settings now exposes the phone-side recycle bin with deleted task cards and a swipe-to-restore action.
- Restoring a deleted task clears `deletedAt`, marks the task as `pendingUpdate`, removes any pending-delete queue entry, and shows the updated pending push count so the restored state can be pushed back to desktop.
- Added local notification preference storage for sync-result and deadline-hint toggles; actual iOS notification authorization/scheduling remains a later notification phase.
- Verification: Debug build for iPhone `卤鸡爪` succeeded, and the updated app was installed and launched with `devicectl`.

## Seqra iOS Stable Sort Fix - 2026-07-01

- Fixed card order changing while scrolling in both iOS `看板` and `待办` when multiple tasks shared the same selected sort key.
- Root cause: both iOS sorting paths used `sorted` with incomplete comparators, so tasks with the same deadline, priority, or status had no deterministic tie-breaker. Swift sorting does not guarantee preserving source order for equal elements, and SwiftUI list refreshes could therefore reshuffle visible cards.
- Unified board and todo sorting through one stable comparator. Each sort mode now falls back to normalized due day, desktop `sortOrder`, localized title, and UUID, so the order produced by selecting a sort mode stays fixed during scrolling/re-rendering.
- Verification: iOS Debug build succeeded for iPhone `卤鸡爪`; the updated app was installed and launched with `devicectl`.

## Seqra Date-Only Sync Repair - 2026-07-01

- Fixed the root cause of desktop/iOS due dates drifting to the current day after round-trip sync: `start_date` and `due_date` are planner day fields, but both desktop and iOS DTO mapping had been parsing them with `ISO8601DateFormatter`, falling back to `Date()` when receiving `yyyy-MM-dd`.
- Desktop `ServerTaskDTO` now parses planner dates as `yyyy-MM-dd` first, keeps ISO parsing only as backward compatibility, and serializes `start_date/due_date` back as pure day strings.
- iOS `ServerTaskDTO` now does the same day-first parsing and sends `start_date/due_date` as `yyyy-MM-dd`; timestamps such as `created_at`, `updated_at`, and `deleted_at` remain ISO strings.
- Hardened the Node sync/task APIs with `normalizeDay()` so old clients that still send ISO timestamps for planner dates are normalized before SQLite writes.
- Repaired the live desktop SQLite data from the verified `seqra-20260630-092525.sqlite` backup and created `seqra-before-date-repair-20260701.sqlite` before writing. Restored active task dates include `西安全新旗舰店拍摄` → `2026-07-15`, `小马可衍生形象制作` → `2026-07-15`, and `剪辑水花青年班录课视频` → `2026-07-31`.
- Fixed the iOS top segmented-control separator artifacts by moving board/todo headers and segment controls outside `List`, leaving only task sections inside the list and softening the segment border opacity.
- Verification: `node --check server/src/routes/sync.js`, `node --check server/src/routes/api.js`, `./scripts/build-native-mac.sh`, and iOS device `xcodebuild` all passed. Installed and launched the updated iOS app on iPhone `卤鸡爪`. Rebuilt and verified `安装包/Seqra-1.4.1-arm64.dmg`, installed the rebuilt `序格.app` to `/Applications`, started the bundled sync server, and verified `http://127.0.0.1:3100/health` plus `/api/v1/tasks` returning restored `yyyy-MM-dd` dates.

## Seqra Mac Sync Service Status Message Fix - 2026-07-01

- Verified the company-network port issue: the LAN sync service was actually running on port 3100, and both `http://127.0.0.1:3100/health` and `http://10.100.31.188:3100/health` returned healthy `seqra-lan-server` responses with `syncGuardVersion = ios-desktop-field-guard-2026-06-30b`.
- Fixed a misleading Settings UI state where a previous red `服务启动失败。请确认 server/ 目录已执行 npm install。` message could remain visible even after the server successfully started.
- Successful server startup now clears/replaces the stale sync message with the active health URL, and successful health checks before pairing clear previous error text.
- Rebuilt `安装包/Seqra-1.4.1-arm64.dmg`; `hdiutil verify` reported the checksum is VALID.

## Seqra iOS Add Task and Card Sizing Fix - 2026-07-01

- Fixed iOS task card priority rail coloring: the left vertical rail now follows desktop priority data only (`高` red, `中` orange/yellow, `低` green), while the card background continues to follow desktop card color.
- Fixed unreliable iOS task creation by replacing the shared optional edit state with an explicit editor route (`new` vs `edit(task)`), preventing stale edited task state from leaking into the add-task sheet.
- New iOS tasks now explicitly save with `pendingCreate`, `lastModifiedBy = ios`, fresh `createdAt/updatedAt`, and `lastSyncedAt = nil`, so local creation and later push detection use the same sync metadata path as edits.
- Task editor save now reports SwiftData save failures with an alert instead of silently swallowing errors.
- Hardened add-task visibility after save: successful creation now clears board search, switches the board to `全览`, aligns the selected date to the new task due date, and merges the new task into the visible task cache so it appears immediately even if SwiftData query refresh is delayed.
- Active/deleted task display now merges SwiftData rows with the pulled/created visible caches instead of choosing only one source, preventing newly created or freshly pulled tasks from being hidden by an already non-empty local query result.
- Board and todo task cards now use fixed heights, with title, metadata, and note text clipped inside the card instead of changing card size based on content length.
- Verification: iOS Debug build succeeded for iPhone `卤鸡爪`, the updated app was installed with `devicectl`, and `com.local.Seqra-iOS` was launched on device.

## Seqra iOS UI Feedback Pass - 2026-07-01

- Slimmed the iOS bottom navigation into a lower Apple Music-style flatglass bar, and added scroll-up collapse behavior that turns it into a bottom-right circular restore button.
- Simplified the iOS `看板` header: it now uses static `任务看板` text, keeps only the taller `周/月/季度/全览` period control, and removes the duplicate week date strip, period task count, and summary card.
- Replaced the large iOS board search field with a compact search icon beside sort and add. Search now opens a lightweight prompt and no longer consumes vertical space.
- Implemented the iOS `待办` ellipsis menu as a real sort menu, added the search icon beside it, and replaced the system segmented picker with the same taller custom segment control used by the board.
- Reduced card redundancy on both board and todo: removed the right-side priority text pill and bottom percentage/progress line while retaining the status/progress pill.
- Updated iOS task card coloring to map desktop `noteColorRaw` values (`paper`, `sage`, `sky`, `lavender`, `wheat`, `peach`) to matching frosted, tinted card surfaces instead of using only a narrow accent strip.
- Verification: `xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS -configuration Debug -destination 'platform=iOS,id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ios/build/DerivedData build` succeeded. `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 ios/build/DerivedData/Build/Products/Debug-iphoneos/Seqra-iOS.app` installed the updated app to iPhone `卤鸡爪`.

## Seqra Sync UX Simplification - 2026-06-30

- Rebuilt the iOS app shell into a three-tab native workflow: `看板`, `待办`, and `设置`, with a floating flatglass/liquid-style bottom bar.
- Redesigned iOS `看板` around desktop-like period work: week/month/quarter/all period switching, horizontal week date selection, search, sort menu, add task, period summary, and richer task cards.
- Redesigned iOS task cards to show task title, module, owner, due date, priority, progress/status, note content, and a desktop-color-inspired accent strip. Edit/delete now live in left-swipe row actions instead of always-visible destructive buttons.
- Added an iOS `待办` view organized by deadline groups: overdue, today, tomorrow, later this week, and future, with status filtering and search.
- Redesigned iOS `设置` into sync and preference management: pairing state, pull/push/pair actions, appearance mode picker, notification/about rows.
- Desktop now watches the shared SQLite task database and automatically reloads when the LAN sync server writes changes, so after iOS pushes a task update/delete the Mac task list updates without opening Settings and clicking sync again.
- Hardened desktop auto-reload from a RunLoop `Timer` to a Swift concurrency polling task; it still checks every 2 seconds, but is less sensitive to window/run-loop state.
- Hardened iOS delete upload detection: task deletion now flows through a shared `markDeleted()` method that increments the local version, clears `lastSyncedAt`, marks `pendingDelete`, and makes the next push include the tombstone even when only the local timestamp changed after the last sync.
- Fixed iOS pull saying it fetched desktop tasks while the task list stayed empty: remote merge now compares local and remote `updatedAt`; it preserves genuinely newer local pending edits, but does not let local `pendingDelete` tombstones hide desktop-visible tasks during an explicit pull. The pull success message now reports both fetched visible count and local visible count.
- Hardened explicit iOS pull further by switching the phone-side pull button to a desktop snapshot replace: it clears local `TaskItem` rows and rebuilds them from the desktop response, so a corrupted local SwiftData state cannot keep reporting `本机显示 0 项`.
- Added an iOS 回收站 entry on the main dashboard. Phone-side deletes now keep a local tombstone in the recycle bin instead of disappearing from the phone state, and push payloads include both visible tasks and recycle-bin tombstones.
- Added visible iOS delete/restore affordances and pending-count diagnostics: deleting a row reports `已标记删除，待推送 X 项`, while push reports how many pending local changes were sent and accepted.
- Added a persistent iOS pending-delete queue in `UserDefaults` as a safety net around SwiftData refresh timing. Every phone-side delete now writes both the SwiftData tombstone and a queued tombstone, the active list hides queued deletes, the recycle bin displays queued deletes, and push always merges queued tombstones into the upload payload.
- Bundled the LAN sync server into the macOS app package. `SettingsView` now starts `Resources/sync-server` with the bundled `Resources/node/bin/node` when available, falling back to the development checkout only for local debug runs.
- Updated native Mac build/package scripts to embed `server/` without `server/data` plus a standalone Node binary before code signing, so the DMG no longer depends on `~/Documents/工作快速排期/server` or `~/.local/bin/node`.
- Added Settings controls for sync service operations: `启动服务`, `停止服务`, and `刷新服务`; refresh stops the current port 3100 listener and starts a fresh server.
- Desktop health checks now reject old sync servers that do not report the expected `syncGuardVersion`, preventing stale Node processes from silently handling phone sync.
- iOS-deleted tasks remain soft-deleted on desktop via `deleted_at`, so they appear in the Mac 回收站 instead of being permanently removed; the existing 15-day recycle-bin retention still applies.
- Verification: `./scripts/build-native-mac.sh` and server `node --check` passed. After connecting iPhone `卤鸡爪`, `xcodebuild` built the Debug iOS app for device `28D36254-E2F2-59E9-AED1-30942B44C034`; `devicectl` installed and launched `com.local.Seqra-iOS` after the delete-upload hardening, pull-visibility merge fix, explicit-pull snapshot replace, iOS recycle-bin addition, and persistent pending-delete queue fix. Rebuilt and installed the iOS Debug app after the three-tab UI redesign; automatic launch was blocked by Codex usage-limit approval, so manual app launch is needed for visual acceptance. Rebuilt `安装包/Seqra-1.4.1-arm64.dmg`; `hdiutil verify` reported VALID, and a mounted DMG inspection confirmed `序格.app` contains `Resources/sync-server` and `Resources/node/bin/node` without bundled server data.

## Seqra iOS Desktop Field Sync Guard - 2026-06-30

- Fixed iOS-to-desktop sync overwriting desktop-only task card colors: iOS no longer sends `note_color` on normal task pushes, and the server preserves the existing desktop `note_color` when an iOS push omits it or sends legacy default `paper`.
- Fixed iOS-to-desktop sync overwriting desktop manual ordering: iOS no longer sends `sort_order` on normal task pushes, and the server preserves the existing desktop `sort_order` when an iOS push omits it or sends legacy default `0`.
- Fixed deleted iOS tasks reappearing or jumping to the front after a desktop sync: iOS pull now merges remote rows instead of deleting and recreating all local SwiftData tasks, so local pending tombstones are not erased before push.
- Fixed iOS list deletion indexing to use the same visible non-deleted task list that the UI renders, avoiding mismatches when tombstone rows still exist locally.
- Server deletion pushes now update only tombstone metadata (`deleted_at`, `updated_at`, `version`, `last_modified_by`, `sync_status`) and preserve desktop card color/order fields.
- Server now handles delete tombstones before optimistic version checks, so a stale iOS delete can still remove the desktop task without being rejected as `version_conflict`.
- Added `syncGuardVersion` to `/health` and `/version`; the fixed server reports `ios-desktop-field-guard-2026-06-30b`.
- Verification: `node --check server/src/config.js`, `node --check server/src/routes/health.js`, `node --check server/src/routes/sync.js`, local HTTP sync simulation, `./scripts/build-native-mac.sh`, and iOS Swift `swiftc -typecheck` passed.

## Seqra 1.4.1 Package - 2026-06-30

- Bumped macOS package metadata to `1.4.1`.
- Includes the iOS sync foundation stability pass and the desktop note editor exit fix.
- Rebuilt again after the iOS desktop-field sync guard so the 1.4.1 DMG now includes the color/order preservation and tombstone merge fixes.
- Rebuilt again after moving iOS delete tombstones ahead of version conflict checks and adding the server `syncGuardVersion` marker.
- Rebuilt again after adding desktop auto-refresh for iOS pushes and sync service start/stop/refresh controls.
- Rebuilt and verified the macOS DMG target `安装包/Seqra-1.4.1-arm64.dmg`; `hdiutil verify` reported the checksum is valid.

## Seqra iOS Tombstone Sync - 2026-06-30

- iOS stores desktop task card `note_color` locally for future display/merge compatibility, but the phone UI does not expose color editing.
- iOS task deletion now marks tasks with `deletedAt`, `pendingDelete`, updated timestamp, and `lastModifiedBy = ios` instead of physically removing SwiftData rows immediately.
- iOS push now includes deletion tombstones so the desktop server can soft-delete matching tasks.
- Desktop sync push now returns the accepted authoritative task row with each accepted item, including server version, updated timestamp, deleted timestamp, and sync status.
- Server-side push records delete sync events when an incoming task has `deleted_at`, and keeps accepted rows in `sync_status = synced`.
- iOS push result handling now applies the returned server task DTO when available, so local version/timestamps/deletion state align with the desktop source of truth.
- Verification: `node --check server/src/routes/sync.js`, `./scripts/build-native-mac.sh`, and iOS Swift `swiftc -typecheck` passed.

## Seqra 1.4.0 iOS Sync Foundation — 2026-06-30

### Desktop Note Editor Stability
- Fixed the native macOS task-card note editor getting stuck in editing mode after typing.
- The AppKit-backed note text view now exits editing when clicking outside the note area, pressing Esc, pressing Command-Return, or resigning first responder.
- Outside-click monitoring is cleaned up when the text view is dismantled, preventing stale event monitors from blocking other card controls.
- Verification: `./scripts/build-native-mac.sh` passed after the note editor fix.

### Stability Pass
- Server schema initialization now always creates and migrates sync-facing tables/columns against an existing Mac SQLite database, including `server_meta`, `sync_events`, `devices`, task sync fields, and server-compatible user/project columns.
- Mac SQLite schema now includes the same sync server support tables and compatibility migrations, so the Node LAN server no longer depends on a fresh database shape.
- Mac task persistence now preserves existing task `version`, `syncStatus`, and `lastModifiedBy` instead of resetting version metadata during repository mapping.
- Settings no longer reads `SMAppService.mainApp.status` while opening the settings page, avoiding the known launch-at-login status crash path.
- iOS tasks now persist sync metadata (`version`, `updatedAt`, `deletedAt`, `syncStatus`, `lastModifiedBy`, `lastSyncedAt`) and push the paired `deviceId`.
- iOS push now sends only pending/never-synced tasks and writes accepted server versions back into SwiftData, reducing accidental version churn on repeated pushes.
- Verification: `node --check server/src/schema.js`, `node --check server/src/routes/sync.js`, temp-HOME server schema open, `./scripts/build-native-mac.sh`, and iOS Swift `swiftc -typecheck` passed. Full iOS generic build reached asset compilation but is blocked by local CoreSimulator/runtime availability (`No available simulator runtimes for platform iphonesimulator`).

### Desktop
- **Server** write CRUD + device pairing + sync push/changes/status endpoints
- Server DB now points to Mac App's SQLite (schema tolerant of existing tables)
- **Mac App** PlannerTask +4 sync fields, PlannerStore auto-stamp + reloadFromDatabase
- **Mac App** ServerConnectionService extended with 10+ API methods + DTO mapping
- **Mac App** Settings 完整重写：WiFi/IP 自动检测 + node 启动 + QR CoreImage 弹窗 + 同步
- Version → 1.4.0 (AppBrand, package.json, Xcode MARKETING_VERSION)

### iOS
- **Phase 1**: SwiftUI project, Dashboard, seed data, installed to iPhone
- **Phase 2**: SwiftData @Model persistence + AddTaskView
- **Phase 3**: AVFoundation QR scanner + POST /api/v1/pairing/verify
- **Phase 4**: GET /api/v1/tasks pull from desktop
- **Phase 5**: POST /api/v1/sync/push to desktop

### Known Issues
- 设置页 crash (AppSettings.launchAtLoginToggleValue → SMAppService) — pre-existing
- 便签编辑 stuck — pre-existing
- 画布 crash (ScrollEnvironmentStorage SIGSEGV) — pre-existing, macOS 26.5 + Xcode 26.6

## Seqra Task Canvas v1.7 Grouping - 2026-06-30

- Added persistent Task Canvas grouping via a nullable `group_id` on canvas items, with backward-compatible SQLite migration.
- Added toolbar, context-menu, and keyboard commands for grouping (`⌘G`) and ungrouping (`⇧⌘G`) selected canvas items.
- Selecting any item inside a group now selects the whole group; additive Shift/Command-click toggles groups as a unit.
- Drag, delete, copy, paste, bring-to-front, and send-to-back now respect grouped selections.
- Copy/paste preserves group structure by assigning pasted groups fresh group IDs, keeping copied groups independent from their originals.

## Seqra Task Canvas v1.6 Alignment Guides - 2026-06-30

- Started `codex/canvas-alignment-guides` from main after merging the verified multi-select branch.
- Added live canvas alignment guides while dragging items or selected groups.
- Added 6px screen-distance snapping for left/center/right and top/center/bottom alignment against stationary canvas items.
- Kept guide rendering inside the scaled world layer with scale-compensated 1px line width, so zoomed canvases retain a crisp guide feel.
- Kept the SQLite schema unchanged; drag positions still persist only once when the gesture ends.
- Verified with `./scripts/build-native-mac.sh`.

## Seqra Task Canvas v1.5 Multi-Select - 2026-06-30

- Added native macOS Task Canvas multi-select using Shift/Command-click.
- Multi-selected items can be moved together by dragging any selected item; positions are persisted together when the drag ends.
- Delete, copy, paste, and context-menu copy now operate on the selected set while preserving item styles, image references, rotation, and layer order.
- Added subtle shared selection outlines and a toolbar count label for multi-selected items; single text selection still shows the existing formatting controls.
- Kept the SQLite schema unchanged and continued using the existing `TaskCanvasRepository` boundary.

## Seqra 1.3.5 Package - 2026-06-30

- Bumped macOS package metadata to `1.3.5`.
- Softened the light theme into a mist-cyan surface system for the app background, sidebar, panels, summary cards, controls, dividers, and muted text.
- Kept the light-mode primary action color on the original Seqra blue so selected states and high-frequency buttons stay clear on the softer background.
- Aligned the main-toolbar appearance toggle with the existing bordered flat-glass controls: the inner active icon button now uses the shared 4pt inset, blue in light mode, cyan in dark mode, and the shared press/selection motion rules.
- Replaced the Snapshot Crossfade motion test with a lighter combined transition: the toolbar button responds immediately, a brief full-window veil covers the redraw, `ContentView` only writes the target preference, and `SeqraApp` remains the single main-window appearance entry. Reduced-motion mode still switches immediately.
- Lifted the dark-mode Task Canvas background from near-black to a softer cyan-neutral surface so the canvas no longer reads as an empty black field.
- Rebuilt and verified the macOS DMG target `Seqra-1.3.5-arm64.dmg`.

## Seqra Dark shadcn Theme Mapping - 2026-06-30

- Mapped the selected shadcn OKLCH theme into the native macOS dark-mode `SeqraTheme` tokens.
- Updated dark app, sidebar, panel, summary, metric, canvas, text, secondary text, field, divider, and control colors toward the new clean cyan-neutral palette.
- Kept the light-mode primary action color on the previous Seqra blue while adding a shared adaptive `SeqraTheme.accent` so primary actions, summary badges, and selected date chips use blue in light mode and the shadcn cyan in dark mode.
- Unified light and dark interaction timing around the shadcn motion feel: shorter ease-out state changes, 1pt press-down feedback, faster hover reveal, and shared popover/collapse motion tokens.
- Moved appearance settings under the General section, standardized the labels to `浅色模式` and `深色模式`, and added a main-toolbar light/dark quick toggle between task density and date selection.
- Narrowed the main-toolbar date selector so its border sits closer to the date content.
- Kept this pass macOS-only; Windows Tauri styling is intentionally untouched because Windows work is being continued on another machine.
- Rebuilt and verified the macOS DMG target `Seqra-1.3.4-arm64.dmg` with the dark-only shadcn theme mapping included.

## Seqra 1.3.4 Package - 2026-06-29

- Bumped macOS package metadata to `1.3.4`.
- Added task-list sorting controls to the main toolbar, next to the density and date controls.
- Replaced the first-pass system sort menu with a custom fixed-width flat-glass selector that shows the active sort mode directly and opens a text-only glass popover.
- Unified the active blue inset across flat-glass segmented controls, week-day chips, sort controls, and density controls so the selected layer has consistent spacing from its border.
- Restored week-day selection to a full-card active fill because the week strip is a row of independent date cards rather than a segmented control.
- Added persisted sort preferences for default/manual order, start date, due date, priority, status, module, and owner.
- Added ascending/descending switching for non-default sort modes while keeping default/manual order tied to drag ordering.
- Changed the previous "添加时间" option into "开始日期" so sorting follows the date shown on the task card.
- Kept drag reorder available only in default/manual sorting to avoid mixing manual order edits with computed sort views.
- Prepared and verified the macOS DMG target `Seqra-1.3.4-arm64.dmg`.

## Seqra 1.3.3 Package - 2026-06-29

- Bumped macOS package metadata to `1.3.3`.
- Reworked task-card hover feedback into a low-cost local effect that only updates the hovered card, removing global pointer tracking and per-card geometry/radial-gradient work.
- Kept the hover look as a restrained full-card surface wash with a subtle stroke and small shadow, avoiding spotlight-style center glow.
- Lightened only the light-mode gray-blue hover wash opacity while preserving the existing stroke and shadow strength, so frosted task cards keep their material feel without darkening as much.
- Kept task-card content unscaled during hover so text, fields, and notes remain crisp.
- Prepared and verified the refreshed macOS DMG target `Seqra-1.3.3-arm64.dmg` with the final light-mode hover tuning included.

## Seqra 1.3.2 Package - 2026-06-29

- Bumped macOS package metadata to `1.3.2`.
- Reworked the add-module popover into a compact one-line layout with a module-name field and a lightweight external checkmark confirm button.
- Refined the add-module confirm button to a smaller 30pt glass icon so it reads as an accessory action instead of competing with the text field.
- Kept add-module confirmation explicit: Enter or the checkmark adds the module, while clicking outside or pressing Esc dismisses without creating a module.
- Adjusted the task-card hover action strip so dark cards keep the white reveal mark while light cards use a subdued frosted gray-black mark for better visibility.
- Restored task-card hover lift with a crisp outer expansion shell and shadow instead of scaling the card content, preserving the larger hover feel without blurring text.
- Prepared and verified the macOS DMG target `Seqra-1.3.2-arm64.dmg`.

## Seqra 1.3.1 Package - 2026-06-28

- Bumped macOS package metadata to `1.3.1`.
- Replaced the task note-color palette with six frosted-glass colors: 月雾青、冷湖蓝、薄藤紫、烛金琥珀、樱雾粉、雾钢蓝.
- Reworked task cards in light and dark mode to use no-gradient tinted frosted-glass layers instead of dark solid cards or simulated highlight gradients.
- Removed the redundant small color dot from the inline "颜色" field while keeping swatches in color-picker menus.
- Removed the 1px top highlight overlay from flat-glass sidebar buttons so dark-mode controls no longer show an unintended white line along the upper border.
- Prepared and verified the macOS DMG target `Seqra-1.3.1-arm64.dmg`.

## Seqra 1.3.0 Package - 2026-06-28

- Bumped macOS package metadata to `1.3.0`.
- Aligned native Xcode `MARKETING_VERSION`, `AppBrand.version`, root package metadata, and package output version to `1.3.0`.
- Prepared the macOS DMG target `Seqra-1.3.0-arm64.dmg`.
- Fixed appearance switching so the main window responds live when changing light/system/dark mode from Settings.
- Reworked dark-mode task cards to use a dark card body with a subtle original note-color tint, dark inner fields, readable light text, and retained priority strips.
- Improved note-color recognition without adding extra card stripes: note colors now have stronger signal colors for card tinting, color-field swatches, and add/edit color pickers in both light and dark mode.

## Seqra Settings Branch - 2026-06-28

- Started `settingtest` for the native macOS settings surface.
- Added a macOS app-menu settings entry under "关于序格" with `⌘,` shortcut.
- Added a flat-glass SwiftUI settings window for startup, window behavior, task defaults, backup, appearance, and motion options.
- Implemented persisted settings for launch at login, X-button behavior, window frame restore, startup focus, default period view, default task module/owner, completed-task visibility, daily backup enablement, backup retention, appearance, task density, and reduced motion.
- Wired settings into real app behavior: startup backup respects the backup settings, X can quit or hide the main window, Dock reopen restores a hidden window, new tasks use configured defaults, task filtering honors completed-task visibility, and task density/motion settings affect the main UI.
- Added a full native dark theme path with shared `SeqraTheme` tokens. The dark theme covers the main planner, sidebar, settings window, add/edit task sheets, module popovers, date picker, recycle-bin task views, Task Canvas toolbar/background, canvas empty state, canvas text defaults, and dark task-card surfaces with retained note-color tinting.

## Seqra UI Detail Polish - 2026-06-28

- Refined the full task-card hover reveal affordance into an inset vertical white home-indicator-style strip with a larger hidden hover target.
- Simplified the floating add-task button into a smaller, more transparent blue flat-glass circle with a custom curved white glass plus mark.
- Documented the current Task Canvas text-rotation limitation: text rotation is usable, but the anchor still needs a later glyph-bounds pass to align exactly to the visual center.

## Seqra 1.2.4 Package - 2026-06-28

- Bumped macOS package metadata to `1.2.4`.
- Aligned native Xcode `MARKETING_VERSION`, `AppBrand.version`, and package output version to `1.2.4`.
- Prepared the macOS DMG target `Seqra-1.2.4-arm64.dmg`.

## Seqra Quick View Filter Polish - 2026-06-28

- Replaced the sidebar quick-view `过往任务` shortcut with `未完成`, matching the daily workflow of checking unfinished versus completed work.
- `未完成` and `已完成` now respect the selected week/month/quarter/all range instead of acting as disconnected global history filters.
- Reworked the floating add-task button icon into a compact task-card-plus glyph that better matches the Seqra task-card visual language.

## Seqra Task Card Canvas Entry Polish - 2026-06-28

- Changed task canvas entry from a date/header-only affordance to passive card-area double-click while keeping interactive controls dedicated to their own actions.
- Replaced always-visible task-card action buttons with a delayed hover reveal from a lightweight tape tab; recycle-bin cards use the same reveal pattern for restore/delete.
- Reused existing `SeqraMotion` reveal timing and added a shared hover delay token to prevent accidental fly-by activation.
- Refined the reveal affordance into a slim vertical side pill on full task cards only; compact overview cards keep their simpler context-menu behavior.
- Fixed text canvas item rotation so text now rotates around its own center, matching image item behavior.

## Seqra 1.2.3 Package - 2026-06-28

- Bumped macOS package metadata to `1.2.3`.
- Aligned native Xcode `MARKETING_VERSION` and package output version to `1.2.3`.
- Prepared the macOS DMG target `Seqra-1.2.3-arm64.dmg`.

## Seqra Motion Test Branch - 2026-06-27

- Started `codex/motiontest` to unify native macOS motion without touching Windows packaging or data schemas.
- Added shared `SeqraMotion` animation tokens for selection, press, hover, reveal, and task-grid changes.
- Replaced scattered button/drag/viewport timing with shared motion tokens while keeping drag/resize frame-by-frame updates non-animated.
- Added missing motion coverage for range navigation, return/current view, module selection updates, import reset, task-grid insert/remove/filter transitions, empty states, and task-card hover lift.

## Windows Phase 1 - Rust SQLite Repository - 2026-06-27

- Replaced Windows Tauri localStorage bridge with Rust SQLite (rusqlite bundled).
- Added `export_planner_json` / `import_planner_json` Tauri commands for data portability.
- Added `create_manual_backup` / `list_backups` Tauri commands with VACUUM INTO and 14-backup retention.
- Pending: Windows host testing, installer packaging, Task Canvas port, restore UI, LAN sync.

## Seqra Task Card Note Editor Polish - 2026-06-27

- Fixed task-card note editor visual jump between display and editing states.
- Unified note display/editor container, padding, background, border, fixed height, font, and line spacing.
- Removed the note editor's default text-view inset/background so entering edit mode only shows the cursor and does not move card content.

## Seqra Task Canvas v1.4 Rotation - 2026-06-26

- Image resize now locks the primary axis at gesture start to prevent width/height driver switching during drag, eliminating jumpy size changes.
- Redesigned resize handle (square chevron) with tooltip.
- Unified coordinate model: all items use screenCenter = worldCenter × canvasScale + canvasOffset; rotation anchor explicitly .center on item-local container.

## Seqra Task Canvas v1.3 Text Formatting - 2026-06-26

- Added Canvas Asset Rules: soft-delete only on item removal, copy/paste reuses imagePath, add-image creates new copy. Multiple items may share the same image file.
- Backward-compatible migration via ALTER TABLE; old items default to 17pt/#1F1F1F/normal/left.
- Toolbar formatting controls appear when a text item is selected: font size +/-, bold, italic, 6-color palette, left/center/right alignment.
- Text renders with the applied font size, weight, italic, color, and alignment.
- Copy/paste preserves text formatting.
- No changes to main task tables or PlannerStore.

## Seqra Task Canvas v1.2 Viewport Controls - 2026-06-26

- Added canvas zoom (0.4–2.0) with +/- buttons, 100% reset, and scale display.
- Added canvas pan by dragging empty background area.
- Added "回到中心" (reset view) and "适配视图" (fit to view) toolbar buttons, all in Seqra flat glass style.
- Item drag/resize translations now scale by canvasScale for correct feel at any zoom.
- Fixed canvas background tiling when zoomed out: background now fills the entire canvas independently of the scaled content layer.
- Fixed canvas layer behavior so selecting, dragging, or resizing an item no longer changes its zIndex; layer order now changes only through explicit bring-to-front / send-to-back or when creating/pasting new items.
- Fixed text layout changes during canvas zoom: text now always lays out at world width then visually scales via scaleEffect, so line wrapping stays consistent at any zoom level.
- Fixed drag/resize coordinate conversion: screen translation now correctly divided by canvasScale, preventing position jumps after zoomed drags.
- ⌘+scroll/trackpad zoom not yet supported; zoom is controlled via toolbar buttons only.

## Seqra Task Canvas v1.1 Polish - 2026-06-26

- Optimized canvas toolbar: now shows task title + date/module/owner info in flat glass style.
- Empty canvas state: centered hint with add text / add image buttons when no items exist.
- Added element context menu: copy, bring to front, send to back, delete.
- Added keyboard shortcuts: Delete, ⌘C, ⌘V, Esc, ⌘Enter.
- Text editing: Esc/⌘Enter to finish, placeholder "双击编辑文字", save on edit end only.
- Image missing protection: gray placeholder block when image file is missing; element remains selectable/draggable/resizable/deletable.
- Clarified that canvas images are displayed from copied canvas-assets files; deleting the original imported image does not break canvas images.
- Fixed image resize flicker by caching NSImage and using compositingGroup layer isolation; minor residual jitter under slow/fast drag remains acknowledged.

## Seqra Task Canvas First Pass - 2026-06-25

- Prepared a `1.2.0-dev` macOS development package for the task canvas feature.
- Added a native macOS per-task free canvas opened by double-clicking a task card title/date area.
- Canvas supports adding text, double-click text editing, adding images, selecting, dragging, resizing, Delete-key removal, and per-task persistence.
- Canvas mode now hides the planner sidebar for a focused task-editing workspace.
- Fixed item selection after adding new text/images so active text editing is committed before another item is selected, and existing canvas items can be selected and brought forward normally.
- Removed default canvas item card borders/backgrounds; images now sit directly on the canvas, and text only shows an adaptive editing box while being edited.
- Fixed canvas item selection and drag so previously added items can be selected and dragged; removed the oversized content-shape rectangle and switched to a combined tap+drag gesture that does not leak to the canvas background.
- Fixed task-card note editing so pressing space or using IME input no longer exits the note field; notes now save when editing finishes instead of on every keystroke.
- Added `task_canvas_items` as an independent SQLite table without modifying existing planner tables.
- Added `TaskCanvasRepository`, `SQLiteTaskCanvasRepository`, and `CanvasAssetService`; canvas UI continues to go through repository boundaries instead of direct SQLite access.
- Canvas images are copied into `~/Library/Application Support/Seqra/canvas-assets/` and SQLite stores local paths only.
- Verified with `./scripts/build-native-mac.sh`.

## Seqra Development Naming Cleanup - 2026-06-25

- Renamed low-risk native macOS development identifiers from the old Xiaoma naming to Seqra:
  - Xcode project path is now `native-mac/Seqra.xcodeproj`.
  - Source folder is now `native-mac/Seqra/`.
  - Target/scheme name is now `Seqra`.
  - App entry file/type is now `SeqraApp.swift` / `SeqraApp`.
- Updated native build and packaging scripts to use the `Seqra` project and scheme.
- Updated the DMG-installed app bundle name to `序格.app` so Finder/Applications shows the Chinese product name while the build target remains `Seqra`.
- Renamed the Windows Tauri Rust library entry to `seqra_windows_tauri_lib`.
- Updated current design preview assets and visible preview branding to `序格`.
- Preserved legacy compatibility identifiers for app identity, old data migration, old backup discovery, LAN defaults, and Windows dev localStorage.

## Seqra Priority Quick Popover Material Polish - 2026-06-25

- Updated only the main-board priority quick-change popover material to match the sidebar add-module popover more closely.
- Kept the three priority color bars' layout and size unchanged.

## Seqra Task Grid Scroll Performance Polish - 2026-06-25

- Reduced task-grid scrolling compositing work by removing repeated real-time shadows from task cards and card field pills.
- Moved task drag-handle hover state into a lightweight per-handle view so pointer hover no longer invalidates the whole task grid.
- Preserved task card layout, drag sorting behavior, note colors, and field interactions.

## Seqra 1.1.4 Scroll And Color Picker Polish - 2026-06-25

- Packaged a new macOS DMG as `Seqra-1.1.4-arm64.dmg`.
- Kept the top workspace controls and summary area fixed while only the task card grid scrolls.
- Restored clearer, longer note color swatches in the add/edit task color picker.
- Synchronized current macOS package/version metadata to `1.1.4`.

## Seqra 1.1.3 Product Rename And Icon Update - 2026-06-25

- Product formally renamed from `小马排期` to `序格 Seqra`.
- Updated native macOS app metadata:
  - App display name: `序格`
  - Bundle product name / app file name: `Seqra.app`
  - Package version: `1.1.3`
  - DMG output: `安装包/Seqra-1.1.3-arm64.dmg`
- Added centralized branding constants in `AppBrand.swift` for Chinese name, English name, version, data directory names, and server compatibility identifiers.
- Replaced the macOS AppIcon and sidebar brand icon with the provided Seqra PNG source.
- Updated sidebar brand text to `序格` while keeping the existing sidebar size and layout.
- Added safe local data directory migration:
  - New support directory: `~/Library/Application Support/Seqra/`
  - On first launch, if the new directory is missing but the legacy directory exists, the app copies the old directory into the new location and preserves the old directory.
  - The main SQLite file is copied from `xiaoma-planner.sqlite` to `seqra.sqlite`; WAL/SHM sidecars are copied when present.
  - Existing `backups/` and `native-planner.json` are carried over.
- Backup files created from 1.1.3 use the `seqra-` prefix while existing `xiaoma-planner-` backups remain visible and restorable.
- Kept the native macOS bundle identifier unchanged (`com.local.xiaomaplan.native`) to avoid macOS treating the app as a separate identity during upgrade.
- Updated visible Windows/Tauri and LAN server branding to Seqra while preserving current data compatibility boundaries.

## Native macOS Flat Glass Controls - 2026-06-24

- Started the appearance pass on `codex/mac-flat-glass-controls` following the remembered flat glass UI direction.
- Added a reusable SwiftUI flat-glass styling layer for native macOS interactive controls:
  - Sidebar module rows, quick-view icons, utility buttons, period segmented control, header weekday buttons, density switch, date selector, date popover buttons, task-card action buttons, selectable task fields, and floating add button.
  - Selected states keep the current blue accent with a subtle material depth.
  - Default states use restrained material, thin light borders, and light shadows rather than heavy glassmorphism.
- Preserved the current layout, task-board density, sidebar structure, task-card sticky-note surfaces, SQLite data path, JSON import/export behavior, and Windows Tauri files.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `./scripts/package-native-mac.sh` passed and produced `安装包/小马排期-1.1.2-arm64.dmg`.
  - `hdiutil verify` reported the DMG checksum is valid.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returned empty after packaging.
- Follow-up form polish:
  - Synced add/edit task date fields to the same height as other form fields.
  - Removed the extra gray overlay from date and owner form fields so they match the module/status/color select fields more closely.
  - Removed redundant icons from the add and edit confirmation buttons; edit now reads `确认修改`.
  - Fixed task-card owner editing so the field can stay focused for typing.
  - Reduced owner-field focus treatment to a light brighten and subtle accent stroke.
  - Removed the floating add button's inner white highlight ring.
  - Preserved the native add/edit sheet animation while replacing repeated live material layers with static light glass fills to reduce presentation-time compositing work.
  - Reduced repeated control and card shadow blur so modal presentation has less GPU overdraw.
- Follow-up flat-glass consistency pass:
  - Matched the task-card owner field default surface to module/status/color fields by removing the default dark overlay.
  - Kept owner/text-field focus as a slight brighten plus weak accent stroke only.
  - Unified select popover rows for priority, module, status, and note color to the same flat-glass row surface.
  - Replaced priority popover's oversized color bars with compact swatches so its texture matches the other pickers.
- Follow-up focus and popover correction:
  - Any non-input click in task cards, add task, or edit task now dismisses active text input focus.
  - Task-card owner editing saves the current owner text before leaving edit mode; unchanged text remains unchanged.
  - Opening date/select popovers or action buttons now clears text focus first.
  - Removed dark swatch outlines from priority/select popovers.
  - Narrowed priority popovers and centered their short labels.
- Follow-up native popover and segmented motion polish:
  - Removed custom popover presentation backgrounds from task selection popovers so date, priority, module, status, and note-color popovers use the same native rendering path as the sidebar add-module popover.
  - Replaced date-cell dark strokes with light flat-glass strokes.
  - Added matched-geometry sliding highlights for the `速览 / 默认` density toggle.
  - Added matched-geometry sliding highlights for the sidebar `周期视图` segmented control, including cross-segment jumps.
- Follow-up main-board priority and density animation polish:
  - Reworked the main-board priority quick picker from large color bars into a compact native popover panel with title and small swatch rows.
  - Optimized the `速览 / 默认` blue selection highlight to a fixed-track spring animation so only the slider moves, reducing visual stutter.
- Follow-up sidebar popover and sliding-selection polish:
  - Removed the sidebar add-module popover title, changed its placeholder to `新增模块名称`, and aligned the text field's right edge with the add button.
  - Restored the main-board priority quick picker to three textless color bars while keeping the native popover rendering path used by sidebar add-module.
  - Unified sliding blue selection highlights for sidebar quick-view buttons, sidebar module filters, sidebar period view, the header week strip, and `速览 / 默认`.
  - Switched the horizontal selectors to fixed-track spring sliders so cross-segment clicks animate the blue block instead of rebuilding button backgrounds.

## Native macOS 1.1.2 Focus Polish - 2026-06-23

- Bumped native macOS package metadata and packaging script to `1.1.2`.
- Fixed the default task-card owner field focus:
  - Owner fields now render as non-editing display pills by default.
  - Clicking the owner field switches only that field into edit mode.
  - App launch no longer opens with the first task card's owner text selected.
- No task data, SQLite schema, JSON import/export, or Windows Tauri behavior changed.

## Windows Tauri Local Functionality Pass - 2026-06-23

- Replaced the Windows Tauri static/mock interaction shell with a functional local-first planner flow:
  - Task create, edit, soft delete, trash restore, permanent delete.
  - Module add, rename, delete; deleting a module moves its tasks to `其他`.
  - Search filters title, module, owner, status, and note.
  - Week/month/quarter/all filtering now uses the selected date.
  - Week day buttons, previous/next period, today, and date input now update the visible period.
  - `速览` cards support right-click edit/restore; `默认` cards expose edit/delete/restore/permanent-delete and move up/down actions.
  - Dragging cards over another card reorders visible tasks.
- Added a local repository implementation backed by Tauri WebView `localStorage` so the installed app persists user edits while the native SQLite repository is still pending.
- Verification:
  - `npm run build` passed in `windows-tauri/`.
  - `npm run dist:win:mac-cross` passed and produced `安装包/小马排期-1.1.1-dev-windows-installer.exe`.
  - `file` identifies the installer as a Windows NSIS self-extracting GUI archive.

## Windows Tauri App Start - 2026-06-23

- Started the Windows Tauri branch on `feature/windows-tauri-app`.
- Set the Windows Tauri dev package version to `1.1.1-dev`.
- Added independent `windows-tauri/` app skeleton:
  - Tauri 2.x config and Rust entry point.
  - React + TypeScript + Vite frontend.
  - Repository boundary for planner data; UI falls back to mock data outside the Tauri runtime.
  - Static first-pass UI for the macOS-like layout: sidebar, period controls, quick views, modules, week header, `速览 / 默认`, summary bar, task-card grid, default-card actions, and floating add button.
- Added Rust schema placeholder matching the current macOS SQLite tables so the next pass can implement the Windows SQLite repository without changing UI boundaries.
- Installed Windows Tauri npm dependencies and generated `windows-tauri/package-lock.json`.
  - Updated to the current Vite/Tauri 2 line (`vite@8.0.16`, `@vitejs/plugin-react@6.0.2`, `@tauri-apps/api@2.11.1`, `@tauri-apps/cli@2.11.3`) and added explicit `esbuild@0.28.1`.
- Added root scripts:
  - `npm run win:dev`
  - `npm run win:web:build`
  - `npm run win:build`
  - `npm run dist:win`
  - `npm run dist:win:mac-cross`
- Added `windows-tauri/scripts/package-windows.ps1` for Windows-host packaging:
  - Runs Tauri build.
  - Copies generated `.exe` / `.msi` installers into root `安装包/`.
  - Uses dev artifact names such as `小马排期-1.1.1-dev-windows-installer.exe`.
- Added `windows-tauri/scripts/package-windows-from-macos.sh` for macOS NSIS cross-builds using Rust, NSIS, LLVM, and `cargo-xwin`.
- Verification:
  - `npm run build` passed in `windows-tauri/`.
  - `npm audit` reports 0 vulnerabilities.
  - Local Vite page returned `HTTP/1.1 200 OK` at `http://127.0.0.1:1420/`.
  - Rust `cargo check` / Windows installer packaging could not run because `cargo` is not installed in PATH on this machine; this Apple Silicon macOS Tauri CLI only exposes macOS bundle types locally.
- No `native-mac/` source files were changed by this Windows Tauri skeleton pass.

## Task Overview Interaction Polish - 2026-06-22

- Hid the sidebar LAN server settings block while server deployment is paused; server connection code remains in place for later phases.
- Repositioned the `速览 / 默认` switch into a right-side header control group next to `指定日期`, using a restrained 12pt gap instead of centering it between the week strip and date selector.
- Improved clickable hit areas across the native workspace:
  - `速览 / 默认` now treats the full segment area as clickable.
  - Header return, week day buttons, sidebar module rows, sidebar utility buttons, data tools, module add, and the floating add button now expose full-button hit areas instead of requiring precise text/icon clicks.
- Polished header alignment:
  - `速览 / 默认` is centered between the week strip and the date selector using equal flexible spacing.
  - Week day buttons now match the height of the density switch and date selector.
- Refined task drag handle behavior:
  - The top drag handle remains functional but is hidden by default.
  - The handle fades in only while hovering the card's top drag zone or while dragging that card.
  - Narrowed the drag hit area to a small centered top handle zone so compact-card edit/delete buttons do not conflict with drag sorting.
- Refined compact overview cards:
  - Removed always-visible edit/delete or restore/permanent-delete buttons from `速览` cards.
  - Added right-click context menu actions for edit/delete, and restore/permanent-delete while viewing the trash.
  - The title/date area gets more horizontal room, so task names prefer a wider first line before wrapping.
  - The compact-card date line now has a fixed position above the module/owner/status pills and no longer shifts downward when task titles wrap.
- Verification:
  - `./scripts/build-native-mac.sh` passed.

## Task Overview Density Toggle - 2026-06-22

- Added a workspace density switch in the main header:
  - `速览 / 默认` sits between the flexible header space and the date selector, using the same height as neighboring header controls and equal horizontal spacing on both sides.
  - Default state remains `默认`, preserving the existing full task-card editing layout.
- Added `速览` task cards:
  - Uses a compact sticky-note card for scanning weeks with more than six tasks.
  - Keeps title, date range, priority strip, module, owner, status, note preview, and compact edit/delete or restore/permanent-delete actions.
  - Omits the note-color field in overview mode; note color remains editable only in the full/default card.
  - Uses a denser adaptive grid so more weekly tasks fit in the default window.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - Debug `.app` was cleaned by the build script.

## Task Card Drag Sorting Fix - 2026-06-22

- Restored native task-card drag sorting:
  - Task cards now expose a top-edge drag handle again.
  - Dragging a card over another visible card reorders the visible board with a restrained animation.
  - Reordering writes back through `PlannerStore.reorderTasks(...)`, persists to SQLite via the repository path, and updates `sort_order`.
  - `全览` now respects persisted task `order` first; default order remains chronological because `normalizeOrder()` initializes order by start date.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `find native-mac -maxdepth 6 -name '*.app' -type d -print` returned empty.

## Documentation Consolidation - 2026-06-22

- Cleaned up handoff.md: removed stale Electron/WidgetKit history (archived to `docs/legacy-electron-and-widget.md`).
- Updated all "Current branch" references to "Was on branch (merged)".
- Added design documents: `docs/SYNC_DESIGN.md`, `docs/server-security.md`, `docs/backup-restore.md`.
- This documentation consolidation had no code/UI changes — no DMG rebuild needed for the doc pass itself.
- Note: Phase 3 Step 4 previously added Mac App server connection code and sidebar UI; verify whether a DMG was rebuilt after that merge (current latest: `安装包/小马排期-1.1.1-arm64.dmg`).

## Phase 3 Step 5 - Win Server Deployment Docs - 2026-06-18

- Added Windows deployment guide and helper scripts:
  - `server/scripts/check-health.js` — health check (configurable SERVER_URL)
  - `server/scripts/start-server.ps1` — PowerShell start helper
  - Windows firewall instructions in README
- Target: 10.100.11.86:3100
- No Mac App changes, no sync, no login, no passwords in files.

## Phase 3 Step 4 - App Server Connection - 2026-06-18

- Added server connection layer to Mac App:
  - `ServerConnectionService` + `ServerConnectionModels`
  - serverBaseURL stored in UserDefaults (key: `xiaomaPlanner.serverBaseURL`)
  - Health check (GET /health) and bootstrap fetch (GET /api/v1/bootstrap)
  - Minimal sidebar UI: URL input + test connection button
- No task sync, no login, no data mutation.

## Phase 3 Step 3 - Server Read-Only API - 2026-06-18

- Added read-only API endpoints (`server/src/routes/api.js`):
  - `GET /api/v1/bootstrap` — server metadata, counts, defaults
  - `GET /api/v1/users` — user list (no password_hash)
  - `GET /api/v1/modules` — modules (by sort_order)
  - `GET /api/v1/projects` — projects (by updated_at desc)
  - `GET /api/v1/tasks` — tasks with query filters (includeDeleted, ownerId, projectId, updatedSince)
- All SQL parameterized; password_hash never returned.
- Unified response format: `{ok, data}`, `{ok, data, count}`, `{ok:false, error:{code,message}}`.
- No POST/PUT/DELETE, no sync, no login, no Mac App changes.

## Phase 3 Step 2 - Server Database Schema - 2026-06-18

- Added full server-side database schema (`server/src/schema.js`):
  - 8 tables: users, projects, project_members, modules, tasks, sync_events, devices, server_meta.
  - tasks table mirrors Mac local schema for future sync.
  - Indexes on tasks, sync_events, project_members, devices.
  - schema_version upgraded from 1 to 2 (idempotent).
- Default data: local_user (我/owner), 5 default modules.
- All initialization idempotent — safe for repeated server restarts.
- No login, no sync APIs, no Mac App changes.

## Phase 3 Step 1 - LAN Server Skeleton - 2026-06-18

- Added lightweight LAN server skeleton under `server/`:
  - Node.js + Express + better-sqlite3.
  - Listens on `0.0.0.0:3100` (configurable via PORT env).
  - SQLite server database at `server/data/xiaoma-planner-server.sqlite`.
  - `server_meta` table auto-initialized with `schema_version`, `server_id`, `created_at`.
  - Endpoints: `GET /health`, `GET /version`.
  - README with Windows firewall and LAN access instructions.
- No Mac App changes. No sync, no login, no user accounts.

## Phase 2 Step 3 - Restore Core Workflow - 2026-06-18

- Added manual restore core workflow to `SQLiteBackupService`:
  - `restoreFromBackup(at:) -> RestoreResult`
  - 6-step flow: validate → pre-restore backup → close → replace → reopen → verify
  - Validates target backup before any modification.
  - Mandatory pre-restore safety backup before file replacement.
  - Cleans old WAL/SHM files alongside main database during replacement.
  - Validates restored database (integrity_check, required tables, row counts).
- New types: `RestoreStatus`, `RestoreResult`.
- No UI, no auto-restore, no PlannerStore changes.
- Restore failure returns clear status — no silent failure.

## Phase 2 Step 2 - Backup Validation And Pre-Restore Protection - 2026-06-18

- Added backup validation capability to `SQLiteBackupService`:
  - `validateBackup(at:) -> BackupValidationResult`
  - Opens backup in SQLite read-only URI mode (`file:/path?mode=ro&immutable=1`).
  - Validates: file existence, .sqlite extension, location inside backups directory, database openability, PRAGMA integrity_check, required tables (tasks/modules/users/projects/sync_state), tasks/modules row counts.
  - Returns clear `BackupValidationStatus` and message for each failure case.
  - Does NOT delete invalid backup files.
  - Not called automatically at startup — methods are available for future UI.
- Added pre-restore protection:
  - `createPreRestoreBackup() throws -> BackupResult`
  - Backs up current main database before a potential restore as `xiaoma-planner-before-restore-yyyyMMdd-HHmmss.sqlite`.
  - Uses SQLite backup API; does NOT restore or overwrite main database.
- Added backup listing:
  - `listBackups() -> [BackupInfo]`
  - Identifies backup kind: automatic / manual / beforeRestore / unknown.
  - Returns url, fileName, createdAt, fileSize, kind.
- Updated `pruneBackups` to include before-restore backups in unified 14-file retention.
- New types: `BackupKind`, `BackupInfo`, `BackupValidationStatus`, `BackupValidationResult`.
- Verified with real backup: integrity_check=ok, tasks=7, modules=5.
- Invalid .sqlite test: fails gracefully without crash.
- No UI, no auto-restore, no PlannerStore changes, no LAN sync.

## Data Layer Phase 2 SQLite Local Backups - 2026-06-18

- Added local SQLite backup protection while keeping SQLite as the primary data source:
  - Main database path remains `~/Library/Application Support/小马排期/xiaoma-planner.sqlite`.
  - Backup directory is `~/Library/Application Support/小马排期/backups/`.
  - App startup now attempts one automatic daily backup after SQLite initialization and startup migration succeed.
  - Automatic backup files use `xiaoma-planner-yyyyMMdd-HHmmss.sqlite`.
  - Manual backup support is reserved through `SQLiteBackupService.createManualBackup()` and writes `xiaoma-planner-manual-yyyyMMdd-HHmmss.sqlite`.
  - Both automatic and manual backups share the retention policy and keep the latest 14 backup files.
- Backup safety:
  - Backups use SQLite's official backup API instead of directly copying a live `.sqlite` file.
  - Because the SQLite backup API reads from the active connection and writes a consistent destination database, it avoids direct `.sqlite` / `.sqlite-wal` / `.sqlite-shm` copy inconsistencies.
  - Cleanup is limited to files inside the backups directory that match the expected backup naming pattern.
- Fallback behavior:
  - If SQLite startup fails and the app falls back to Legacy JSON, logs now include the backups directory path.
  - Backup restore is not automatic and no current SQLite file is overwritten; choosing a backup to restore is reserved for a later phase.
- No UI, PlannerStore business logic, JSON deletion, sync, login, multi-user, LAN, or Windows work was added.

## Data Layer Phase 1 SQLite Stability - 2026-06-17

- Stabilized SQLite as the primary local data source:
  - Single-task `saveTask` now keeps `sync_status = synced` in the first local-only phase.
  - Single-task `deleteTask` now keeps `sync_status = synced` while still setting `deleted_at`.
  - Real sync states remain schema-reserved; no LAN sync, server sync, login, or conflict flow was added.
- Verified SQLite failure and edge cases with an isolated temporary database:
  - Missing SQLite file is created automatically.
  - Corrupt SQLite fails cleanly so startup can fall back to Legacy JSON.
  - Empty SQLite with missing JSON skips migration without crashing.
  - Malformed legacy JSON migration fails before touching SQLite or writing a backup.
  - Malformed manual JSON import logs an error and preserves existing SQLite data.
- Verified data mappings:
  - `PlannerTask.note` maps to SQLite `description` and back.
  - `PlannerTask.owner` maps to SQLite `owner_name` and back.
  - `PlannerTask.deletedAt` maps to SQLite `deleted_at` and back.
  - `PlannerTask.order` maps to SQLite `sort_order` and back.
  - `modules` remains consistent with task module values.
  - JSON export still uses old `PlannerData` with `note` and `owner` fields.
- Clarified continuity:
  - SQLite remains the default source of truth.
  - `native-planner.json` remains on disk for legacy compatibility and import/export.
  - Future sync work must go through `PlannerRepository`, not direct JSON reads/writes.

## Data Layer Phase 1 SQLite Default Storage - 2026-06-17

- Switched the app startup path from Legacy JSON to SQLite as the default planner storage:
  - `XiaomaPlannerApp` now creates `LegacyJSONPlannerRepository`, `SQLiteDatabase`, and `SQLitePlannerRepository` during initialization.
  - Startup runs `PlannerMigration.migrateIfNeeded(...)` before creating `PlannerStore`.
  - `PlannerStore` receives `SQLitePlannerRepository` after migration succeeds or safely skips.
- Kept the safe fallback path:
  - If SQLite initialization or startup migration fails, the app logs a clear `[PlannerStorage]` error and falls back to `LegacyJSONPlannerRepository`.
  - `native-planner.json` is not deleted or moved.
- Updated Store defaults:
  - `PlannerStore()` now prefers `SQLitePlannerRepository`.
  - If SQLite cannot initialize, Store falls back to `LegacyJSONPlannerRepository`.
- Kept JSON compatibility:
  - Manual export still writes old `PlannerData` JSON.
  - Manual import still accepts old `PlannerData` JSON and now writes the imported data into SQLite when SQLite is the active repository.
- Added a custom SQLite database URL initializer for `SQLiteDatabase` so smoke tests can use isolated temporary databases without touching user data.
- Verification:
  - Moved the existing SQLite aside, kept the real `native-planner.json`, launched the Debug app, and confirmed automatic migration of 7 tasks and 5 modules into SQLite.
  - Confirmed `native-planner.json` remained in place.
  - Confirmed a timestamped `native-planner.legacy_backup-20260617-104649.json` was generated because the standard legacy backup already existed.
  - Launched the app a second time and confirmed migration skipped with `skippedSQLiteAlreadyHasData`.
  - Ran an isolated SQLite-backed PlannerStore smoke test covering add, edit, trash, restore, permanent delete, module add/rename/delete, legacy JSON export, and legacy JSON import.
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.

## Data Layer Phase 1 Store Repository Routing - 2026-06-17

- Routed `PlannerStore` through the unified `PlannerRepository` interface without switching to SQLite:
  - `XiaomaPlannerApp` explicitly injects `LegacyJSONPlannerRepository`.
  - `PlannerStore` still defaults to `LegacyJSONPlannerRepository` for tests and previews.
  - Existing task and module business functions continue to mutate in-memory state and call the unified `save()`.
- Added minimal repository URL helpers for old-format JSON import/export:
  - `exportLegacyJSON(to:)`
  - `importLegacyJSON(from:)`
- Updated Store data access:
  - `load()` reads tasks and modules from the repository.
  - `save()` writes the current `PlannerData` through the repository.
  - `exportData(to:)` exports the repository's old `PlannerData` JSON format.
  - `importData(from:)` imports old `PlannerData`, reloads Store memory, cleans expired trash, and saves through the same repository path.
- Kept JSON behavior unchanged for users:
  - Main data file remains `~/Library/Application Support/小马排期/native-planner.json`.
  - SQLite is not the default data source.
  - No automatic migration was added.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - A temporary PlannerStore smoke test using a throwaway JSON file passed add, reload, edit, trash/restore/permanent delete, module add/rename/delete, legacy export, and legacy import.

## Data Layer Phase 1 Debug Migration Entry - 2026-06-17

- Added a DEBUG-only launch argument entry for migration verification:
  - `--migrate-json-to-sqlite`
  - Release builds do not execute this entry.
  - Normal app startup is unchanged when the argument is absent.
- Fixed Debug build configuration so the migration entry is actually compiled into Debug builds:
  - The native Xcode project now sets `SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG` for the Debug configuration.
- Expanded migration result logging:
  - legacy JSON path and existence,
  - SQLite existing-data state,
  - migration or skip status,
  - migrated task count,
  - migrated module count,
  - legacy backup path,
  - failure reason.
- Kept `PlannerStore` on the original JSON data source. No UI, widget, login, server, LAN sync, or automatic migration flow was added.
- Manual test:
  - Add `--migrate-json-to-sqlite` to the Debug scheme Run arguments in Xcode, or run the Debug app executable with that argument.
  - Confirm SQLite at `~/Library/Application Support/小马排期/xiaoma-planner.sqlite`.
  - Confirm backup at `~/Library/Application Support/小马排期/native-planner.legacy_backup.json` or its timestamped variant.
- Manual verification performed:
  - First run migrated 7 tasks and 5 modules from `native-planner.json`, created `xiaoma-planner.sqlite`, and wrote `native-planner.legacy_backup.json`.
  - Second run detected existing SQLite data and skipped without duplicating records.

## Native macOS 1.1.1 Sidebar Fit And Mainline Replacement - 2026-06-16

- Bumped native macOS package metadata to `1.1.1`:
  - Root package version.
  - Native Xcode `MARKETING_VERSION`.
  - `scripts/package-native-mac.sh` DMG version.
- Refined sidebar period controls:
  - Replaced the system segmented picker with a native-looking custom segmented control so `周 / 月 / 季度 / 全览` are truly equal width and equal height.
  - Kept the period selector aligned to the quick-view buttons and search field.
- Refined recycle-bin header controls:
  - The return button now matches the date selector height.
  - The recycle-bin date selector is capped to a shorter width and stays right-aligned instead of stretching across the header.
- Mainline:
  - This native SwiftUI build is the replacement path for the previous Electron macOS build.
  - Removed the old Electron entrypoint, renderer shell, Electron mac packaging script, and Electron icon assets from the main project shape.
  - Root package scripts now point to the native macOS build/package scripts.
- Verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt and verified `安装包/小马排期-1.1.1-arm64.dmg`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned no residual app bundles after packaging.

## Native macOS Sidebar And Summary Layout Polish - 2026-06-16

- Applied `$impeccable` product-register review for this sidebar and summary pass:
  - Kept the app in a restrained native-tool register: fewer labels, one control vocabulary, consistent sizes, and state-led motion only.
- Refined the sidebar:
  - Removed the secondary `原生工作台` subtitle so the brand header only shows `小马排期`.
  - Matched the period segmented control height to the quick-view icon row.
  - Reworked the calendar period controls into a centered date label plus one row for previous, today, and next.
  - Standardized sidebar utility button height, width behavior, pressed feedback, and disabled opacity.
- Refined the main workspace:
  - Enlarged and centered the top date selector icon and date text stack.
  - Centered summary copy vertically inside the summary panel and allowed it to scale down when the text becomes dense.
  - Centered metric card labels and values, using monospaced digits so multi-digit counts remain visually centered.
- Verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.

## Native macOS Summary Badge And Form Alignment - 2026-06-16

- Enlarged the summary panel badge:
  - `总/结` now uses a larger font.
  - The vertical blue badge is wider and taller so the text has enough breathing room.
- Fixed quick-add and edit form owner alignment:
  - The owner text field now centers its text like the adjacent module, status, color, and priority fields.
- Added the period overview mode:
  - The sidebar period selector now includes `全览` beside week, month, and quarter.
  - `全览` shows all non-deleted task cards and sorts them by task start date by default.
  - The period selector keeps only the top `周期视图` label; the segmented control no longer repeats the same text.
- Verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.

## Native macOS Module And Task Editing - 2026-06-16

- Fixed recycle-bin actions:
  - Deleted task cards now show restore and permanent-delete actions instead of edit and normal delete.
  - Permanent deletion requires a confirmation alert and removes the task from local data.
  - Restored cards now immediately resync their local card state, so the top-right actions switch back to edit and normal delete after restore.
- Added module management in the sidebar:
  - Module preset rows now keep the sidebar clean and expose rename/delete through a right-click context menu.
  - Renaming a module that is already used by tasks shows a confirmation alert before synchronizing those tasks to the new module name.
  - Deleting an unused module preset shows a confirmation alert and removes the preset.
  - Deleting a module already used by tasks now asks for a replacement module first, then confirms and synchronizes affected task cards to the chosen module.
- Added task-card editing:
  - Task cards now show an edit icon beside the trash/restore control.
  - Editing opens a task form prefilled with the selected card content.
  - Applying edits requires a second confirmation before changes are written to the task.
  - Closing/canceling the edit form leaves the original task unchanged.
- Refined summary panel labeling:
  - The summary badge is now a vertical blue rectangle with `总` and `结` stacked and centered.
  - The badge aligns to the summary panel's top and left inner padding.
- Verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.

## Native macOS Responsive Field Grid And Module Naming - 2026-06-16

- Refined task-card responsive behavior:
  - Module, owner, status, and color now use equal-width flexible columns instead of fixed `108pt` boxes.
  - The four shallow gray field boxes now resize horizontally with the card while keeping equal outer padding and equal inter-field spacing.
  - Field text is centered inside each box; owner input text is also center-aligned while editing.
- Improved picker layout:
  - Note-color picker rows now use a stable two-column layout: longer color swatches on the left and left-aligned text on the right.
  - Priority and note-color picker rows keep their full-row click target.
- Reworked module creation:
  - Sidebar module `+` now opens a naming popover instead of immediately creating `新模块`.
  - Empty input does not create a module; clicking outside simply dismisses the popover.
  - Confirmed module names are added and selected immediately.
- Verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg` at about `2026-06-16 15:11`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.

## Native macOS Compact Card Width And Picker Polish - 2026-06-16

- Tightened task-card horizontal density:
  - Reduced the adaptive task-grid minimum width from `390` to `300`, so cards no longer stretch into oversized wide panels.
  - Standardized task-card module, owner, status, and color field boxes at `108pt` with matching label size, value size, fill, stroke, and spacing.
  - Selectable field values now compact to five characters plus `...` when custom values are too long for the fixed box.
  - Restored the note editor to a three-line-friendly `70pt` height while keeping the card shorter than the earlier oversized layout.
- Improved selector visuals and hit areas:
  - Priority selector rows in the quick-add sheet now use a left color rail in the selected field and longer color bars in the opened picker.
  - Priority and note-color popover rows are full-row clickable instead of requiring the user to click only the visible color block.
  - Note-color popover swatches were lengthened and kept centered with their labels so the popup remains readable.
- Verification:
  - `./scripts/build-native-mac.sh` passed before packaging.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg` at about `2026-06-16 14:29`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty after packaging.
  - Rebuilt DMG size at build time: about `2.7M`.

## Native macOS Field Box Fix - 2026-06-16

- Replaced macOS `Menu`-label based task fields with explicit button + popover selectors so shallow gray field boxes render reliably.
- Unified the four task-card fields:
  - module, owner, status, and color now use the same label size, value size, field height, gray fill, stroke, and two-column alignment.
  - Field values were enlarged to improve at-a-glance reading.
- Further shortened task cards:
  - Card minimum height reduced from `232` to `208`.
  - Note editor height reduced from `72` to `54`.
  - Vertical spacing and padding were tightened.
- Priority strip interaction:
  - The left priority color strip now uses a wider transparent button and popover color choices instead of a `Menu`.
- Quick-add sheet:
  - Module, status, color, and priority selectors now use the same explicit popover field component as task cards.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.
  - Mounted latest DMG app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, `CFBundleShortVersionString = 1.1.0`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty.
  - Rebuilt DMG size at build time: about `2.5M`.

## Native macOS Task Card Alignment Pass - 2026-06-16

- Refined native task-card density and alignment:
  - Reduced card minimum height from `270` to `232`.
  - Reduced note editor height from `88` to `72`.
  - Reduced task-card shadow weight so cards feel more like quick notes.
  - Standardized module, owner, status, and color field spacing with matching distance to card edges.
  - Forced module/status/color selectable fields into the same shallow gray filled field style as the owner input.
  - Kept the left priority strip visible and widened its click target so the strip area reliably opens the priority menu.
- Reworked the quick-add sheet to match task-card reading order:
  - work title,
  - start/end dates plus priority,
  - module plus owner,
  - status plus note color,
  - note body.
  - Date, menu, priority, and owner controls now share the same filled-field visual language.
- Sidebar selection polish:
  - Quick-view and module active states now use the same blue as the period/day selection state.
- Workspace density:
  - Reduced adaptive task-grid minimum width from `430` to `390`.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - Build cleanup removed `native-mac/build/Debug/小马排期.app`.
  - `./scripts/package-native-mac.sh` passed after the UI changes, rebuilding `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed after the rebuild.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty.
  - Rebuilt DMG size at build time: about `2.5M`.

## Native macOS 1.1.0 DMG Build - 2026-06-16

- Bumped native macOS package version metadata to `1.1.0`:
  - `package.json` and `package-lock.json`.
  - Native Xcode `MARKETING_VERSION`.
  - `scripts/package-native-mac.sh` DMG version.
- Current native DMG target:
  - `安装包/小马排期-1.1.0-arm64.dmg`.
- Verification:
  - `./scripts/package-native-mac.sh` passed.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.
  - Mounted DMG app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, and `CFBundleShortVersionString = 1.1.0`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty after packaging.
  - DMG size at build time: about `2.7M`.

## Native macOS Impeccable Implementation Pass - 2026-06-16

- Implemented the approved native UI refinement direction after the v2 preview feedback.
- Task card changes:
  - Reduced text crowding by allowing task titles to wrap to two lines.
  - Increased task-card minimum height to keep the layout readable instead of over-compressed.
  - Increased the note editor height so one normal sentence fits comfortably.
  - Changed module/status/color menu fields to shallow gray filled fields with no down-arrow icon.
  - Removed the closed-state note-color preview swatch from task cards; color swatches remain inside the opened color menu list.
  - Kept the owner field as an editable text input, with inactive gray styling and active white styling.
- Quick-add sheet changes:
  - Reworked the sheet into a medium-width quick-add surface, balancing the earlier large modal and the too-small preview drawer.
  - Aligned module, owner, and status horizontally in one row.
  - Aligned start date, due date, and priority controls in the next row.
  - Changed add-task menu fields to the same shallow gray filled style with no down-arrow icon.
  - Removed the closed-state note-color preview swatch; color swatches remain in the opened color list.
- Workspace density:
  - Increased adaptive task-card minimum width from `400` to `430` and spacing from `12` to `14`, avoiding the squeezed two-column look.
- Verification:
  - `./scripts/build-native-mac.sh` passed three times after implementation.
  - All build runs cleaned `native-mac/build/Debug/小马排期.app`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty after the build.

## Native macOS Impeccable Review Preview - 2026-06-16

- Installed and invoked the `impeccable` design skill for the native macOS planner UI review.
- Added `PRODUCT.md` so `impeccable` has a stable product-register context for future design work.
- Produced a non-code preview mockup before implementation:
  - `design-previews/xiaoma-native-impeccable-preview.svg`
  - `design-previews/xiaoma-native-impeccable-preview.svg.png`
- Persisted the first native UI critique snapshot:
  - `.impeccable/critique/2026-06-16T01-39-34Z__native-mac-xiaomaplanner.md`
  - Baseline score: `24/40`, with two P1 issues around task-card form weight and default-window density.
- Current review direction:
  - keep the app in a restrained native macOS product style,
  - reduce card/form visual weight,
  - improve default-window scan density,
  - preserve the left priority color rail and low-saturation note colors,
  - simplify the add-task surface without touching SwiftUI implementation yet.
- Verification:
  - `node /Users/monarch/.codex/skills/impeccable/scripts/context.mjs` reads the new product context.
  - `node /Users/monarch/.codex/skills/impeccable/scripts/detect.mjs --json native-mac/XiaomaPlanner/ContentView.swift native-mac/XiaomaPlanner/TaskCardView.swift native-mac/XiaomaPlanner/AddTaskView.swift` returned `[]`.
  - QuickLook generated a PNG preview from the SVG mockup.
  - `node /Users/monarch/.codex/skills/impeccable/scripts/critique-storage.mjs trend native-mac-xiaomaplanner 5` returned the first baseline snapshot.

## Native macOS 1.0.1 Developer Build - 2026-06-16

- Cleaned native build app bundle outputs:
  - `scripts/build-native-mac.sh` now removes `native-mac/build/Debug/小马排期.app` after signing by default, preventing Debug builds from being indexed as an extra Launchpad app.
  - Set `KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh` only when a temporary Debug `.app` bundle is needed for inspection.
  - `scripts/package-native-mac.sh` now removes both `native-mac/build/Release/小马排期.app` and `native-mac/build/Debug/小马排期.app` after DMG creation and verification.
  - Existing Debug/Release `.app` leftovers were removed from `native-mac/build/`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` now returns no app bundles after build/package runs.
- Refined native task-card interactions:
  - Enlarged the priority strip click target to cover the full left side of the card.
  - Priority selection menu now shows three color-only choices instead of text labels.
  - Owner input returns to its inactive gray style after pressing Return or clicking away.
- Added note-color previews:
  - Home task-card color menu now shows a swatch next to the current color and every menu option.
  - Add-task color menu uses the same swatch treatment.
- Bumped project/native version metadata to `1.0.1`:
  - Native `MARKETING_VERSION = 1.0.1`.
  - Native product name is now `小马排期.app` instead of `小马排期 Native.app`.
  - `package.json` and `package-lock.json` are also aligned to `1.0.1`.
- Added `scripts/package-native-mac.sh` for native DMG packaging:
  - Builds the Release SwiftUI app.
  - Ad-hoc signs the app.
  - Creates `安装包/小马排期-1.0.1-arm64.dmg`.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `./scripts/build-native-mac.sh` cleaned `native-mac/build/Debug/小马排期.app` after the Debug build.
  - `./scripts/package-native-mac.sh` passed with escalated `hdiutil` access after sandboxed `hdiutil create` reported `设备未配置`.
  - `./scripts/package-native-mac.sh` cleaned `native-mac/build/Release/小马排期.app` and `native-mac/build/Debug/小马排期.app` after packaging.
  - `hdiutil verify 安装包/小马排期-1.0.1-arm64.dmg` passed.
  - Native build cleanup check confirmed no `.app` bundles remain under `native-mac/build`.
  - Release app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, and `CFBundleShortVersionString = 1.0.1`.

## Native macOS Task Card Microfix - 2026-06-16

- Fixed native task-card priority strip rendering:
  - Priority color is now drawn as a full-height pure color strip on the left edge of the card.
  - The priority menu uses a transparent hit area over the strip, so clicking the strip still changes low/medium/high priority.
- Refined the owner field visual state:
  - Owner input is light gray while inactive.
  - Owner input switches to a normal white field with accent stroke while focused.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Sticky Note Interaction Pass - 2026-06-16

- Reworked native task-card priority back into a sticky-note style:
  - Removed the separate left priority control panel.
  - Added a clickable high-saturation left color strip for priority.
  - Priority colors now map to low/medium/high as green/yellow/red and remain stronger than the card note color.
- Cleaned the native sidebar module area:
  - Removed the always-visible `新增模块名称` input field.
  - The sidebar `+` button now creates a unique `新模块`, `新模块 2`, etc.
- Redesigned the native add-task sheet to match the sidebar visual language:
  - Uses the app icon in the header.
  - Groups fields into compact 工作 / 排期 / 属性 / 便签 panels.
  - Replaces scattered pickers with single-chevron menu fields and color priority buttons.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Card and Icon Polish - 2026-06-15

- Added the existing `小马排期` horse/calendar icon to the native SwiftUI app:
  - Created `native-mac/XiaomaPlanner/Assets.xcassets`.
  - Added a macOS `AppIcon.appiconset` generated from `build/icon.png`.
  - Added `SidebarIcon.imageset` and replaced the sidebar `排` placeholder with the app icon.
  - Updated the Xcode project resources phase and `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`.
- Refined native task card priority display:
  - Priority now uses a fixed-width left panel instead of a small top-left badge.
  - The panel keeps a stable size when the window is resized and remains clickable for changing priority.
- Simplified native menu affordances:
  - Module/status/color fields now hide the system menu indicator and show a single right-side down arrow, matching common macOS dropdown visual language.
- Verification:
  - `python3 -m json.tool` passed for all new asset catalog `Contents.json` files.
  - `./scripts/build-native-mac.sh` passed and emitted `AppIcon.icns` plus `Assets.car`.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Layout Refinement - 2026-06-15

- Removed the duplicated native window title by switching the SwiftUI window to a hidden title bar; the sidebar brand remains the single app identity.
- Reworked the native main header into one compact row:
  - title, week-strip buttons, and date selector now share the same line,
  - the previously empty top band is reclaimed,
  - week buttons and metrics were tightened to fit the default window better.
- Let the sidebar module list occupy the available vertical space instead of leaving a large unused block above personal data tools.
- Replaced the system graphical `DatePicker` with a custom large Monday-first calendar grid:
  - day cells are larger and easier to click,
  - clicking a date immediately applies it and closes the popover,
  - the same control is reused by the top date selector and add-task start/end dates.
- Redesigned native task cards for readability:
  - date range stays directly under the task title,
  - module/status/color are shown through full-width menu fields instead of narrow truncated pickers,
  - owner remains editable inline,
  - note area is more compact so the board can show more work at once.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Density Pass - 2026-06-15

- Improved the native SwiftUI app's default-window information density:
  - Quick-view controls now use compact horizontal icon buttons instead of three full-width vertical buttons.
  - Main workspace title was reduced and the duplicate view chip was removed.
  - Week-strip day buttons, metrics, and outer workspace padding were tightened.
  - Task grid minimum card width was reduced from `330` to `250`, allowing more cards to appear in the default window.
- Added a direct return path from recycle bin / non-current quick views:
  - The right header shows a compact `返回当前周期` button when not in the current-cycle view.
- Restored the personal data tools as weak icon-only actions:
  - Trash, export, and import now appear as icons with tooltips.
  - Native JSON export/import uses `NSSavePanel` and `NSOpenPanel`.
- Replaced small system field date pickers in the native UI with a larger custom date selector:
  - Top date control and add-task start/end controls open a larger graphical calendar popover.
  - Selecting a date closes the popover immediately, avoiding the tiny field-calendar confirmation friction.
  - Add-task start-date changes still sync the end date forward when needed.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Scaffold - 2026-06-15

- Started the native macOS rewrite in an isolated `native-mac/` folder without removing or replacing the current Electron app.
- Added a minimal Xcode SwiftUI project:
  - `native-mac/XiaomaPlanner.xcodeproj`
  - `native-mac/XiaomaPlanner/XiaomaPlannerApp.swift`
  - `native-mac/XiaomaPlanner/PlannerModels.swift`
  - `native-mac/XiaomaPlanner/PlannerStore.swift`
  - `native-mac/XiaomaPlanner/ContentView.swift`
  - `native-mac/XiaomaPlanner/TaskCardView.swift`
  - `native-mac/XiaomaPlanner/AddTaskView.swift`
- Implemented the first native app slice:
  - Codex-style left sidebar plus main workspace.
  - Week / month / quarter view switching.
  - Monday-to-Sunday Gregorian week strip.
  - Module filtering and module creation.
  - Current / past / done / recycle bin quick views.
  - Local JSON persistence at `~/Library/Application Support/小马排期/native-planner.json`.
  - Seed tasks, task cards, editable owner/module/status/color/note, priority selector, recycle/restore, and add-task sheet.
- Added `scripts/build-native-mac.sh`:
  - Uses project-local `.swift-module-cache`.
  - Builds `native-mac/build/Debug/小马排期 Native.app`.
  - Ad-hoc signs the Debug app after build.
- Added `native-mac/build/` to `.gitignore`.
- Verification:
  - `plutil -lint native-mac/XiaomaPlanner.xcodeproj/project.pbxproj` passed.
  - `./scripts/build-native-mac.sh` passed.
  - `codesign --verify --deep --strict --verbose=2 native-mac/build/Debug/小马排期 Native.app` passed.

## Native macOS Environment - 2026-06-15

- Verified the local native macOS development environment for the planned SwiftUI rewrite:
  - Xcode `26.5` build `17F42` is installed.
  - `xcode-select` points to `/Applications/Xcode.app/Contents/Developer`.
  - Swift toolchain is Apple Swift `6.3.2`.
  - Xcode license check passes.
  - `swiftc`, `actool`, and `ibtool` are available through `xcrun`.
  - SwiftUI import succeeds when using the project-local `.swift-module-cache`.
- Current environment notes:
  - Homebrew is not installed and is not required for the native app rewrite.
  - No valid code-signing identities are installed, so Developer ID signing/notarization is not ready yet.
  - Widget work remains lower priority; the native migration can start with the main SwiftUI macOS app first.

## 0.1.2 - 2026-06-15

- Fixed the module sidebar actions:
  - Replaced system `prompt` module add/rename flows with an in-app modal so the sidebar `+` and per-module `改` buttons work reliably in Electron.
  - Centered the module `+` button glyph.
  - Kept module deletion behavior unchanged: deleting a module preset does not delete task cards.
- Improved task card controls:
  - The top-left priority badge is now a clickable select, so priority can be changed directly on the card.
  - Custom select arrows now have more right-side breathing room and no longer sit tight against the edge.
- Updated the macOS widget identity and layout:
  - Bumped package version to `0.1.2`, host app id remains `com.local.xiaomaplan`, and widget bundle id is `com.local.xiaomaplan.widget`.
  - WidgetKit kind changed to `XiaomaPlannerWidget` to help macOS stop reusing the old widget registration cache.
  - Widget App Group lookup now prefers `group.com.local.xiaomaplan` and keeps the old `group.com.local.workplanner` fallback.
  - Medium widgets now use a compact two-column grid and can show up to 4 small task cards; large widgets can show up to 8.
  - Xcode project `MARKETING_VERSION` was aligned to `0.1.2`; the verified packaged widget Info.plist already reported `0.1.2`.
- Rebuilt and verified `安装包/小马排期-0.1.2-arm64.dmg`:
  - `hdiutil verify` passed.
  - Extracted host app reports `CFBundleDisplayName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan`, and `CFBundleShortVersionString = 0.1.2`.
  - Extracted widget reports `CFBundleDisplayName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.widget`, `CFBundleShortVersionString = 0.1.2`, and `CFBundleVersion = 3`.
  - Extracted app contains `Contents/PlugIns/WorkPlannerWidget.appex` and `Contents/Resources/icon.icns`.
  - `codesign --verify --deep --strict` passed on the extracted app, and `release/mac-arm64` contains no intermediate `.app`.
  - A second post-verification rebuild after the `MARKETING_VERSION` metadata cleanup was blocked by the tool usage limit; the existing `0.1.2` DMG remains the verified deliverable.

## 0.1.0 - 2026-06-15

- Released bugfix package version `0.1.1`:
  - Widget extension `CFBundleName`, `CFBundleDisplayName`, and package mac `extendInfo` now explicitly use `小马排期` to stop the widget gallery from showing the old app name after reinstall.
  - Widget sample data now includes multiple tasks, and the large widget uses a two-column grid of smaller task cards instead of stretching one card.
  - Task-card drag sorting now reorders the visible board live while dragging, with neighboring cards shifting out of the way like desktop icons; releasing the drag writes the current visual order to task `order`.
  - Default task `order` is initialized by start date once, so untouched boards are chronological while manual drag order remains persistent afterward.
  - Card layout was refined again: date range moved under the task title, module/owner are centered as a symmetric row, and status/color are centered as a second symmetric row.
  - Rebuilt `安装包/小马排期-0.1.1-arm64.dmg`; `hdiutil verify` passed, extracted host and widget Info.plist both report `小马排期`, `codesign --verify --deep --strict` passed, and `release/mac-arm64` contains no intermediate `.app`.
- Fixed the second feedback pass:
  - Top header dragging now treats only real controls as `no-drag`, so blank header areas remain draggable.
  - Month/quarter visibility continues to use date overlap; verified a `2026-06-29` to `2026-07-05` task appears in June, July, Q2, and Q3.
  - Task lists now sort by task start date first, with manual drag order used only as a same-date tiebreaker.
  - Sidebar modules can be renamed or deleted; deleting a module removes the sidebar preset only and does not delete existing task cards.
  - Task cards can edit module and owner directly.
  - The quick-add module field is now a populated select instead of being stuck on one text value.
  - Task card layout was tightened into aligned grids with fixed note editor height.
  - Added a packaged-app startup call to `pluginkit` to register and enable `WorkPlannerWidget.appex` on macOS.
  - Replaced the app icon with a flatter redraw that preserves the original horse pose, calendar, and leaves while removing the black edge and heavy 3D look.
  - Rebuilt `安装包/小马排期-0.1.0-arm64.dmg`; `hdiutil verify` passed, `codesign --verify --deep --strict` passed on the extracted app, `WorkPlannerWidget.appex` and `Resources/icon.icns` were present, and `release/mac-arm64` contained no intermediate `.app`.
- Renamed the app from `工作快速排期` to `小马排期` across the Electron window title, app product name, sidebar brand, WidgetKit display name, and export filename.
- Added an imagegen-created app icon:
  - Prompt: Q-style half-body horse with a symbolic calendar behind it.
  - Runtime asset: `src/assets/app-icon.png`.
  - Build icon source: `build/icon.png`.
  - `iconutil` currently reports `Invalid Iconset` even for a generated pure-color test iconset on this machine, so mac packaging uses the PNG icon source and lets electron-builder generate `Resources/icon.icns`.
- Improved native app feel by disabling text selection globally while keeping `input` and `textarea` selectable for copying/editing.
- Added task-card drag sorting:
  - Drag from the top edge of a task card.
  - Drop before/after another visible task card with a lightweight insertion indicator.
  - Sort order persists in task data and is reused by the desktop widget feed.
- Expanded the macOS widget from a single medium-only family to small, medium, and large:
  - Small shows one compact task card.
  - Medium shows at least three task cards.
  - Large shows more weekly cards.
- Updated Swift/Xcode helper scripts to use project-local `.swift-module-cache` and `native/build/DerivedData`, avoiding sandbox writes to user cache/DerivedData folders.
- Rebuilt and verified the renamed mac DMG:
  - Final deliverable: `安装包/小马排期-0.1.0-arm64.dmg`
  - `hdiutil verify 安装包/小马排期-0.1.0-arm64.dmg` passed.
  - Extracted zip app contains `Contents/PlugIns/WorkPlannerWidget.appex`.
  - Extracted zip app contains `Contents/Resources/icon.icns`.
  - Extracted zip app `app.asar` contains `src/assets/app-icon.png`.
  - `codesign --verify --deep --strict` passed on `/tmp/xiaoma-planner-zip-check/小马排期.app`.
  - `release/mac-arm64` no longer contains either `工作快速排期.app` or `小马排期.app`.
- Created the local desktop work planner app with an Electron shell and plain HTML/CSS/JS frontend.
- Reworked the UI into a Codex-like sidebar plus main workspace:
  - Sidebar owns view switching, calendar period navigation, search, and module filters.
  - Main workspace shows the active period, Monday-to-Sunday Gregorian week strip, summary, and task cards.
  - Removed the previous slogan/header copy.
- Added a floating bottom-right add button that opens a smooth quick-add task drawer.
- Added local task persistence through `localStorage`.
- Generated and verified the macOS arm64 DMG installer:
  - Final deliverable: `安装包/工作快速排期-0.1.0-arm64.dmg`
  - Intermediate electron-builder output: `release/工作快速排期-0.1.0-arm64.dmg`
  - Verification: `hdiutil verify release/工作快速排期-0.1.0-arm64.dmg` passed.
- Added project handoff notes and ignored large generated installer artifacts in `release/` and `安装包/`.
- Updated mac packaging so `npm run dist:mac` copies DMG files into `安装包/` and removes the intermediate `release/mac-arm64/工作快速排期.app` to avoid duplicate Launchpad app entries.
- Added task recycle bin behavior:
  - Delete now moves tasks into 回收站 instead of permanently removing them.
  - Recycle bin tasks can be restored quickly.
  - Deleted tasks are automatically removed after 15 days.
- Added top date tools for quickly viewing tasks on a specific date; weekly date chips are clickable.
- Added low-saturation, high-lightness note colors: paper, sage, sky, lavender, peach, and wheat.
- Added custom module presets from the sidebar `+` button; preset modules can be selected to filter tasks.
- Added sidebar shortcuts for current cycle, past tasks, completed tasks, and recycle bin.
- Added weakly styled personal data import/export controls at the bottom of the sidebar.
- Shortened sidebar period display from full dates to `26-6-16` style.
- Fixed quarter navigation and summary display so quarterly summaries are not clipped.
- Added Electron-side preparation for macOS desktop widgets:
  - Writes medium widget source data for current-week notes to the app userData widget folder.
  - Widget data uses task title plus execution date and includes note content/color metadata.
  - Registers `workplanner://task/<id>` deep links so a future WidgetKit widget can open the matching task.
  - Highlights the opened task inside the app when a deep link is received.
  - Full native WidgetKit compilation is waiting for a full Xcode install; current machine only had Command Line Tools when checked.
- Fixed feedback items after Xcode install:
  - Added draggable Electron window regions to the top title area and sidebar brand area while keeping controls clickable.
  - Moved 回收站 into the weak personal data area beside 导出 and 导入.
  - Changed note color behavior so the whole task card uses the selected low-saturation color, not only the note area.
  - When the start date is changed later than the current due date, the due date now immediately syncs to the selected start date.
  - Verified the date sync in the browser preview with `2026-06-30`.
- Added native macOS WidgetKit source scaffold:
  - `native/WorkPlannerWidget/WorkPlannerWidget.swift` implements a medium desktop widget showing current-week notes.
  - Widget rows display task title plus execution date and link to `workplanner://task/<id>`.
  - Widget source prefers App Group `group.com.local.workplanner` and falls back to the verified development Application Support JSON path.
  - Added `Info.plist`, entitlements placeholder, README, and `scripts/check-widget-swift.sh`.
  - Added packaged app protocol metadata for the `workplanner` URL scheme.
  - Verified WidgetKit Swift source with `./scripts/check-widget-swift.sh`.
- Added a minimal Xcode project and build script for the WidgetKit extension:
  - `native/WorkPlannerWidget.xcodeproj`
  - `scripts/build-widget.sh`
  - Verified it builds `native/build/Release/WorkPlannerWidget.appex`.
- Updated mac packaging so `npm run dist:mac` builds the widget first and asks electron-builder to embed `WorkPlannerWidget.appex` under `Contents/PlugIns`.
- Fixed widget signing by ad-hoc signing `WorkPlannerWidget.appex` after Xcode build and before electron-builder packaging.
- Rebuilt the mac DMG successfully with the embedded widget extension:
  - `工作快速排期.app/Contents/PlugIns/WorkPlannerWidget.appex`
  - `codesign --verify --deep --strict` passed on the packaged app extracted from the zip artifact.
  - `hdiutil verify 安装包/工作快速排期-0.1.0-arm64.dmg` passed.
