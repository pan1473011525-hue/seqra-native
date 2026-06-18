# 小马排期 Handoff

## Current State

- Project path: `/Users/monarch/Documents/工作快速排期`
- App type: native SwiftUI macOS app. The native build is now the replacement path for the previous Electron macOS build.
- App display name/product name: `小马排期`.
- Current package version: `1.1.1`.
- Product design context: `PRODUCT.md` now exists and marks the default design register as `product`.
- Frontend stack: plain HTML/CSS/JavaScript, no React/Vite build step.
- Data storage:
  - Native macOS source of truth: SQLite at `~/Library/Application Support/小马排期/xiaoma-planner.sqlite`.
  - Data path: `UI -> PlannerStore -> PlannerRepository -> SQLitePlannerRepository -> xiaoma-planner.sqlite`.
  - `LegacyJSONPlannerRepository` remains for old JSON migration, import/export, and startup fallback.
  - Legacy JSON file remains `~/Library/Application Support/小马排期/native-planner.json`; do not delete it during data-layer work.
- Current git branch: `phase3/win-server-deploy-docs`.

## Latest Data Layer Pass - 2026-06-18

- Phase 1 SQLite storage has been merged into `main`:
  - `before-sqlite-storage-merge -> 260273f`
  - `phase1-sqlite-storage-ready -> 255bed1`
  - `phase1-sqlite-storage-merged -> 0859242`
- Phase 2 first small step is on branch `phase2/sqlite-backup`.
- Added local SQLite backup protection:
  - New service: `native-mac/XiaomaPlanner/Data/SQLiteBackupService.swift`.
  - Backup directory: `~/Library/Application Support/小马排期/backups/`.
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

- Current branch: `deepseek-backend`.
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

- Current branch: `phase2/sqlite-restore-core`.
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

- Current branch: `phase3/lan-server-skeleton`.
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

- Current branch: `phase3/server-schema`.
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

- Current branch: `phase3/server-readonly-api`.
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

- Current branch: `phase3/app-server-connection`.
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

- Current branch: `phase3/win-server-deploy-docs`.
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

## Latest Native UI Pass - 2026-06-16

- Current user-facing target: native macOS `小马排期` version `1.1.1`.
- Data-layer upgrade branch status:
  - Active phase branch: `feature/json-to-sqlite`.
  - Added SQLite data models, `SQLitePlannerRepository`, `LegacyJSONPlannerRepository`, and `PlannerMigration.migrateIfNeeded(...)`.
  - UI data source has not been switched; `PlannerStore` still uses the original JSON flow.
  - Debug-only migration verification is available with the launch argument `--migrate-json-to-sqlite`.
  - The Xcode Debug configuration explicitly sets `SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG`; without this, the `#if DEBUG` migration entry is compiled out even from a Debug build.
  - The debug entry logs legacy JSON existence/path, SQLite existing-data status, migration/skip status, migrated task/module counts, backup path, and failures.
  - Manual test in Xcode: edit the `XiaomaPlanner` scheme, add `--migrate-json-to-sqlite` under Run arguments, then run the Debug scheme.
  - Manual CLI test after producing a Debug app bundle: run `native-mac/build/Debug/小马排期.app/Contents/MacOS/小马排期 --migrate-json-to-sqlite`.
  - The migration copies `native-planner.json` to `native-planner.legacy_backup.json`; if that exists, it writes a timestamped backup instead.
  - Manual CLI verification on 2026-06-17 migrated 7 tasks and 5 modules from `/Users/monarch/Library/Application Support/小马排期/native-planner.json` into `xiaoma-planner.sqlite`, created `native-planner.legacy_backup.json`, and a second run skipped safely because SQLite already had data.
  - Fifth small step routed `PlannerStore` through the `PlannerRepository` protocol while keeping `LegacyJSONPlannerRepository` as the default and explicitly injected app repository.
  - `PlannerStore.load/save/importData/exportData` now call repository methods; task/module business functions still mutate in-memory `tasks/modules` and call the unified `save()`.
  - A temporary smoke test using a throwaway JSON file verified add, reload, edit, trash/restore/permanent delete, module add/rename/delete, legacy JSON export, and legacy JSON import without touching the real user data file.
  - Sixth small step switched the app's default startup repository to SQLite: `XiaomaPlannerApp` creates `LegacyJSONPlannerRepository`, `SQLiteDatabase`, and `SQLitePlannerRepository`, runs `PlannerMigration.migrateIfNeeded(...)`, then injects SQLite into `PlannerStore`.
  - If SQLite initialization or startup migration fails, the app logs `[PlannerStorage] SQLite startup failed...` and falls back to `LegacyJSONPlannerRepository` instead of silently showing empty data.
  - `PlannerStore` default construction now prefers `SQLitePlannerRepository`; it falls back to Legacy JSON only if SQLite cannot initialize.
  - Real startup test moved the existing SQLite aside, kept `native-planner.json`, launched the Debug app, and verified automatic migration of 7 tasks and 5 modules plus timestamp backup `native-planner.legacy_backup-20260617-104649.json`; a second launch skipped migration because SQLite already had data.
  - A temporary isolated SQLite smoke test verified SQLite-backed add, edit, trash/restore/permanent delete, module add/rename/delete, legacy JSON export from SQLite, and legacy JSON import into SQLite.
  - Seventh stability step verified SQLite auto-creation, corrupt SQLite open failure for startup fallback, empty SQLite + missing JSON startup skip behavior, bad JSON migration failure without backup creation, bad import JSON preserving current SQLite data, and legacy JSON export shape.
  - Field mapping verified in SQLite: `PlannerTask.note` <-> `tasks.description`, `owner` <-> `owner_name`, `deletedAt` <-> `deleted_at`, and `order` <-> `sort_order`.
  - Local-only phase keeps `sync_status = synced` for insert/import, `saveTask`, and `deleteTask`; real sync statuses remain schema-reserved for future sync work.
  - Future LAN/offline sync work must not read/write JSON directly; it must use `PlannerRepository` or a repository-level extension so SQLite remains the source of truth.
- Latest editing pass:
  - Version metadata was bumped to `1.1.1` in the root package, native Xcode project, and native DMG packaging script.
  - The sidebar period selector now uses a custom SwiftUI segmented control so `周 / 月 / 季度 / 全览` are truly equal width and equal height while preserving the restrained native look.
  - Recycle-bin header controls were tightened: the back button matches the date selector height, and the date selector uses a shorter fixed width aligned to the right.
  - Native SwiftUI macOS is the main replacement path for the old Electron macOS build.
  - The old Electron entrypoint, renderer shell, Electron mac packaging script, and Electron icon assets were removed. Root package scripts now call the native macOS build/package scripts.
  - `$impeccable` product-register review was applied to the sidebar and summary polish: the pass favors fewer labels, consistent control sizes, centered scan targets, restrained state feedback, and native macOS familiarity over decorative treatment.
  - Sidebar brand now only shows `小马排期`; the `原生工作台` subtitle was removed.
  - Sidebar period selector and quick-view icon row now share the same `34pt` control height. The period selector keeps four equal segments: `周 / 月 / 季度 / 全览`.
  - Calendar range controls now show the range label centered above a single row of previous, today, and next controls; all three controls share the quick-view row height and restrained pressed/disabled feedback.
  - The top date selector uses a larger calendar icon, centered title/date text, and a taller pill.
  - Summary panel text is vertically centered, semibold, and allowed to scale down when dense. Metric cards center labels and monospaced values so multi-digit counts remain visually centered.
  - Recycle-bin task cards show restore plus permanent-delete actions. Permanent delete uses a confirmation alert and calls `PlannerStore.permanentlyDelete`.
  - Restored task cards now resync their local `TaskCardView` state so card actions switch back to edit and normal delete immediately after restore.
  - Sidebar module rows stay visually clean; module rename/delete actions are exposed through a right-click context menu.
  - Renaming a module that is used by existing tasks shows a confirmation alert; confirming calls `PlannerStore.renameModule`, which synchronizes matching task modules.
  - Deleting an unused module preset removes only the preset; active module selection falls back to `全部`.
  - Deleting a module already used by tasks opens a replacement-module chooser, then a confirmation alert; confirming calls `PlannerStore.deleteModulePreset(_:replacingTasksWith:)` and synchronizes matching task modules to the chosen replacement.
  - Task cards now expose an edit icon next to delete/restore.
  - Edit opens `EditTaskView`, prefilled from the selected task. It only writes changes after the user clicks `应用修改` and confirms the second alert.
  - Summary panel uses a larger vertical blue `总/结` badge aligned with the summary panel padding.
  - Quick-add and edit task forms center the owner text field value to match the surrounding selector fields.
  - `PlannerViewMode` now includes `全览`; the sidebar period segmented control has four equal items and hides the duplicate picker label.
  - `全览` shows all non-deleted task cards and sorts by task start date before end date/title.
- Latest 1.1.1 packaging pass:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.1-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.1-arm64.dmg` passed.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned no app bundles after packaging.
- Latest responsive field-grid pass:
  - `TaskCardView` no longer fixes module, owner, status, and color to `108pt`; the four fields now live in equal-width flexible columns.
  - When cards resize, only the shallow gray value boxes stretch/shrink horizontally while labels, gaps, and card padding remain consistent.
  - Field text is centered; the owner `TextField` uses centered editing text too.
  - Note-color popover rows use a two-column visual structure: color swatch left, label right, with the whole row clickable.
  - Sidebar module `+` now opens a naming popover; empty input dismissed by clicking elsewhere creates no module.
- Latest card-density pass:
  - `ContentView.taskGrid` now uses adaptive card minimum width `300`, reducing cards from wide panels toward compact quick-view cards.
  - Select values longer than five characters are displayed as five characters plus `...`.
  - Owner remains an editable text field, with inactive shallow gray styling and active white/accent styling.
  - Note editor remains `70pt` high so cards still show roughly three lines of note text after width reduction.
- Latest picker pass:
  - Quick-add priority uses the shared selector with a selected left color rail.
  - Priority picker color bars are longer, and the whole row is clickable.
  - Note-color picker swatches are longer and centered with labels.
- Latest verification:
  - `./scripts/build-native-mac.sh` passed and cleaned the Debug `.app`.
  - `./scripts/package-native-mac.sh` rebuilt `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed after the latest package.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` must stay empty after each build/package to avoid duplicate Launchpad icons.

## Implemented Features

- Codex-style layout with a left sidebar and main workspace.
- Sidebar controls:
  - Week / month / quarter switching.
  - Gregorian calendar period navigation with short `26-6-16` style dates.
  - Search across task title, module, owner, note, and status.
  - Module filters and custom module presets from the sidebar `+` button.
  - Current cycle, past tasks, completed tasks, and recycle bin shortcuts.
  - Weakly styled personal data import/export controls at the bottom.
- Week view starts on Monday and ends on Sunday.
- Main workspace:
  - Active period title and week strip.
  - Clickable week date chips and a top date input for quickly focusing a specific date.
  - Work summary directly below period controls.
  - Task cards with clickable/editable priority, editable module, dates, editable owner, status, editable note, and low-saturation note colors.
  - Task cards can be reordered by dragging the top edge; cards shift live while dragging, and releasing the drag persists the current visual order.
  - Existing task order is initialized by start date once through `work-planner-local:order-version = date-default-v1`; after that, manual drag order is authoritative.
- Bottom-right floating add button opens a quick-add drawer with smooth animation.
- Delete moves tasks to a recycle bin instead of removing them immediately.
- Recycle bin tasks can be restored and are automatically cleaned after 15 days.
- Quarter navigation uses exact calendar quarters, and the summary panel is allowed to expand so quarterly summaries are not clipped.

## macOS Desktop Widget Prep

Historical note: this section documents the earlier Electron + WidgetKit experiment. The current `main` branch is native SwiftUI macOS and no longer uses the Electron entrypoint, renderer shell, or electron-builder packaging path.

True desktop widgets require a native macOS WidgetKit extension built with full Xcode. At the time of this pass, `xcodebuild -version` failed because the active developer directory was Command Line Tools only:

```text
xcode-select: error: tool 'xcodebuild' requires Xcode
```

Electron-side groundwork already added:

- `electron/preload.cjs` exposes `window.plannerBridge`.
- `electron/main.cjs` writes widget source data through `planner:write-widget-data`.
- Widget source JSON path at runtime:

```text
<Electron app userData>/widget/week-notes.json
```

- Verified development runtime path:

```text
/Users/monarch/Library/Application Support/小马排期/widget/week-notes.json
```

- Legacy development runtime path:

```text
/Users/monarch/Library/Application Support/work-planner-local/widget/week-notes.json
```

- Current widget data model:
  - title: `本周便签`
  - subtitle: short Monday-Sunday week range
  - notes: up to 8 current-week non-deleted tasks
  - each note includes task id, title, module, status, note, noteColor, start/end, `dateLabel`, and `openUrl`
- Default widget display contract:
  - supports small, medium, and large macOS widget sizes
  - medium size uses a compact two-column grid and shows up to four task cards
  - shows one week of notes
  - visible row text should be task title plus execution date
  - clicking a note should open `workplanner://task/<id>`
- App deep link support:
  - `workplanner://task/<id>` focuses the matching task.
  - The renderer highlights the opened task briefly with `.work-card.spotlight`.
- Native WidgetKit source now exists under `native/WorkPlannerWidget/`:
  - `WorkPlannerWidget.swift`
  - `Info.plist`
  - `WorkPlannerWidget.entitlements`
  - `README.md`
- `scripts/check-widget-swift.sh` type-checks the WidgetKit source with the macOS SDK.
- `scripts/build-widget.sh` builds the native widget extension through `native/WorkPlannerWidget.xcodeproj`.
- `package.json` includes electron-builder `protocols` metadata for `workplanner`.
- `package.json` also includes `extraFiles` to place `native/build/Release/WorkPlannerWidget.appex` at `Contents/PlugIns/WorkPlannerWidget.appex` inside the packaged mac app.
- `scripts/package-mac.cjs` now runs `scripts/build-widget.sh` before invoking electron-builder.
- `scripts/build-widget.sh` ad-hoc signs the `.appex` after Xcode build. This is required because electron-builder refuses to sign the host app when embedded subcomponents are unsigned.
- The WidgetKit source has been type-checked successfully with:

```bash
./scripts/check-widget-swift.sh
```

- The widget extension has been built successfully with:

```bash
./scripts/build-widget.sh
```

- Full mac packaging with the widget now succeeds:

```bash
npm run dist:mac
```

- Verified packaged app contents after extracting `release/工作快速排期-0.1.0-arm64-mac.zip`:

```text
工作快速排期.app/Contents/PlugIns/WorkPlannerWidget.appex
```

- Verified packaged app signing:

```bash
codesign --verify --deep --strict --verbose=2 /tmp/workplanner-zip-check/工作快速排期.app
```

Result: valid on disk and satisfies its Designated Requirement.

- Verified Info.plist URL scheme:

```text
CFBundleURLSchemes: workplanner
```

- Remaining native integration work:
  - install the latest DMG and verify macOS shows the widget in the desktop widget picker,
  - configure signing/App Group for reliable distribution.

## Current Feedback Fixes

- The app now has Electron drag regions:
  - `.workspace-head` is draggable.
  - `.brand` is draggable.
  - Interactive controls remain `no-drag`, but blank gaps inside the header are draggable.
- Text selection is disabled globally so title/sidebar/buttons do not turn into selectable text during window dragging; `input` and `textarea` remain selectable.
- 回收站 now lives in the bottom personal data group with 导出 and 导入.
- Task note colors now tint the full `.work-card` background with low-saturation colors.
- The add-task start date field now calls `syncEndDateWithStart`; if start is later than due date, the due date is immediately set to the start date.
- Task cards now have a top-edge drag handle for smooth manual ordering within the currently visible task list.
- Sidebar modules can be renamed or deleted. Deleting a module only removes the sidebar preset and leaves existing task cards untouched.
- Task cards now support editing module and owner directly from the card.
- The quick-add module field is a select populated from the module list, fixing the one-option/stuck module behavior.
- Card layout has been tightened into aligned fields with fixed note editor height.
- Latest card layout pass:
  - date range sits directly under the task title,
  - module and owner are a symmetric two-column row,
  - status and card color are a symmetric two-column row.
- Cross-boundary visibility was verified with a `2026-06-29` to `2026-07-05` task:
  - June: visible
  - July: visible
  - Q2: visible
  - Q3: visible
- The app has been renamed to `小马排期` in Electron/product/UI/widget display surfaces.
- imagegen generated a Q-style horse plus symbolic calendar icon:
  - Source generated image: `/Users/monarch/.codex/generated_images/019eca1a-4743-75e2-ae73-e41375033afc/ig_0aba8f89a1107b4d016a2fbafcfb808198b43365f00ae784e9.png`
  - App asset: `src/assets/app-icon.png`
  - Build icon source: `build/icon.png`
  - `iconutil` currently returns `Invalid Iconset` even for a pure-color test iconset in this environment, so package config points to the PNG icon source and electron-builder generates `Contents/Resources/icon.icns`.
- The latest icon replacement keeps the original icon's design elements and horse pose/action, but redraws them as a flatter illustration:
  - Source generated image: `/Users/monarch/.codex/generated_images/019eca1a-4743-75e2-ae73-e41375033afc/ig_0471e52532ca5361016a2fc4052d3881919cc08b3773b4fb6c.png`
  - Build icon: `build/icon.png` at 1024x1024.
  - Runtime sidebar icon: `src/assets/app-icon.png` at 256x256.
- macOS widget registration:
  - `electron/main.cjs` now calls `/usr/bin/pluginkit -a <embedded appex>` and `/usr/bin/pluginkit -e use -i com.local.xiaomaplan.widget` on packaged mac app startup.
  - Version was bumped to `0.1.1`, Widget extension `CFBundleVersion` to `2`, and mac `extendInfo` now explicitly sets `CFBundleDisplayName`/`CFBundleName` to `小马排期` to refresh the widget gallery name.
  - Widget sample data now contains multiple tasks; the large widget lays tasks out as two columns of smaller cards.
  - If the widget still does not appear after installing the DMG into `/Applications` and launching the app once, the remaining likely blockers are macOS extension registration cache or the need for proper Developer ID signing/App Group configuration.
- Current 0.1.2 feedback pass:
  - Sidebar module add/rename no longer uses system `prompt`; both actions open an in-app module dialog.
  - The module sidebar `+` button glyph is centered.
  - Card priority is now a clickable select styled like the original priority badge.
  - Card select arrows have wider right padding and custom arrow positioning.
  - The host app id is `com.local.xiaomaplan`; the WidgetKit extension bundle id is `com.local.xiaomaplan.widget`.
  - WidgetKit kind is `XiaomaPlannerWidget` to avoid old-name widget cache reuse.
  - Widget App Group candidates prefer `group.com.local.xiaomaplan` and keep `group.com.local.workplanner` as fallback.
  - Medium widget cards use a compact two-column grid and can show up to four task cards; large can show up to eight.
  - Xcode project `MARKETING_VERSION` is aligned to `0.1.2`; the verified packaged widget Info.plist already reported `0.1.2`.
- Browser preview verification:
  - Data buttons showed `回收站`, `导出`, `导入`.
  - Utility buttons showed `当前周期`, `过往任务`, `已完成`.
  - A sage-colored task card rendered as `rgb(237, 245, 237)`.
  - Changing start date to `2026-06-30` synced due date and due-date min to `2026-06-30`.

## Xcode Status

- `xcodebuild -version` now reports Xcode 26.5 build 17F42.
- Xcode license has been accepted, and git/build tools work again.
- Native macOS rewrite environment check:
  - `xcode-select -p` points to `/Applications/Xcode.app/Contents/Developer`.
  - `swift --version` reports Apple Swift 6.3.2 targeting arm64 macOS.
  - `xcrun --find swiftc`, `xcrun --find actool`, and `xcrun --find ibtool` all resolve inside Xcode.
  - `swift -e 'import SwiftUI; print("SwiftUI OK")'` passes when `CLANG_MODULE_CACHE_PATH` points to the project-local `.swift-module-cache`.
  - Without a project-local module cache, Swift tries to write `/Users/monarch/.cache/clang/ModuleCache` and fails under Codex sandbox permissions.
  - `security find-identity -v -p codesigning` reports `0 valid identities found`; local/ad-hoc builds are fine, but Developer ID signing and notarization still need a signing certificate.
  - Homebrew is not installed; no Homebrew dependency is currently required for the native SwiftUI migration.
- Native migration priority:
  - Start with a main SwiftUI macOS app.
  - Keep WidgetKit lower priority until the core planner UI/data layer is stable.

## Native macOS Rewrite

- Native app work has started in an isolated folder:

```text
/Users/monarch/Documents/工作快速排期/native-mac
```

- The current Electron app remains in place and is not replaced yet.
- Native Xcode project:

```text
native-mac/XiaomaPlanner.xcodeproj
```

## Impeccable Design Review Preview

- The `impeccable` skill was installed under `/Users/monarch/.codex/skills/impeccable`.
- `PRODUCT.md` was added because `impeccable` reported `NO_PRODUCT_MD`; it captures the native planner as a restrained product UI, not a marketing/brand surface.
- No SwiftUI UI code has been changed for this review pass yet.
- Preview artifacts:

```text
design-previews/xiaoma-native-impeccable-preview.svg
design-previews/xiaoma-native-impeccable-preview.svg.png
```

- First critique snapshot:

```text
.impeccable/critique/2026-06-16T01-39-34Z__native-mac-xiaomaplanner.md
```

- Baseline impeccable score: `24/40`.
- P1 issues recorded:
  - task cards still feel too much like mini forms,
  - default-window density is still too low for fast scanning.
- Proposed UI direction before implementation:
  - keep the Codex-like sidebar plus main workspace,
  - make the sidebar quieter and more compact,
  - compress the header, week strip, metrics, and summary so the default window can show more work cards,
  - make task cards read more like compact notes and less like mini forms,
  - retain the clickable left priority color rail,
  - keep module/owner and status/color as aligned pairs,
  - simplify the add-task sheet into compact sidebar-language rows.
- Detector note:
  - `detect.mjs` returned `[]` for the SwiftUI files; this skill's deterministic scanner is mostly Web/HTML oriented, so the native review relies on source inspection and visual mockup judgment.

## Latest Native UI Implementation Pass

- Implemented the latest task-card/add-task field-box feedback in SwiftUI.
- Files touched:
  - `native-mac/XiaomaPlanner/TaskCardView.swift`
  - `native-mac/XiaomaPlanner/AddTaskView.swift`
  - `native-mac/XiaomaPlanner/ContentView.swift`
- Task cards:
  - task title can wrap to two lines,
  - card minimum height is now `208`,
  - note editor height is now `54`,
  - module/status/color controls no longer use macOS `Menu` label rendering; they are explicit buttons with popover selectors so the shallow gray field boxes render reliably,
  - dropdown arrow symbols remain removed from selectable fields,
  - closed-state note-color swatches were removed from cards; swatches remain inside the opened color list,
  - owner remains a text input with inactive gray and active white styling,
  - module/owner and status/color fields use matching label size, value size, height, spacing, and edge distance,
  - the left priority color strip now uses a wider transparent button and popover color choices instead of a `Menu`.
- Workspace:
  - adaptive card minimum width is now `390`,
  - task grid spacing changed from `12` to `14`.
- Quick add:
  - sheet width is now `660`,
  - field order now matches the task card: title, dates/priority, module/owner, status/color, note,
  - date, priority, module, status, color, and owner controls share the same gray filled-field style,
  - module/status/color/priority use the same explicit popover selector as task cards,
  - module/owner and status/color rows align horizontally and vertically.
- Sidebar:
  - quick-view and module active states now use the same blue as the period/day selection state.
- Verification:
  - `./scripts/build-native-mac.sh` passed.
  - Build cleanup removed `native-mac/build/Debug/小马排期.app`.
  - `./scripts/package-native-mac.sh` passed after the field-box fixes, rebuilding `安装包/小马排期-1.1.0-arm64.dmg`.
  - Script-level `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed after the rebuild.
  - Mounted latest DMG app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, `CFBundleShortVersionString = 1.1.0`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty.

- First SwiftUI source files:
  - `native-mac/XiaomaPlanner/XiaomaPlannerApp.swift`
  - `native-mac/XiaomaPlanner/PlannerModels.swift`
  - `native-mac/XiaomaPlanner/PlannerStore.swift`
  - `native-mac/XiaomaPlanner/ContentView.swift`
  - `native-mac/XiaomaPlanner/TaskCardView.swift`
  - `native-mac/XiaomaPlanner/AddTaskView.swift`
- First native app slice implemented:
  - left sidebar plus main workspace,
  - week / month / quarter view switching,
  - Monday-to-Sunday Gregorian week strip,
  - module filter and simple module creation,
  - current / past / done / recycle bin quick views,
  - summary panel,
  - task cards with editable priority, module, owner, status, color, and note,
  - add-task sheet,
  - recycle/restore behavior,
  - local JSON persistence.
- Current native layout refinement:
  - `XiaomaPlannerApp.swift` uses `.windowStyle(.hiddenTitleBar)` so the native title bar no longer repeats `小马排期` above the sidebar brand.
  - `ContentView.swift` keeps the main header in one compact row: workspace title, weekly day strip, and the date selector share the same horizontal band.
  - The sidebar module section now expands vertically, reducing the unused blank area above the personal data icon tools.
  - The native date selector is now a custom large Monday-first grid instead of the small system graphical `DatePicker`; selecting a day immediately applies and closes the popover.
  - `TaskCardView.swift` uses readable menu fields for module/status/color instead of narrow truncated pickers, keeps owner inline-editable, and reduces note/card height for denser scanning.
- Current native card/icon polish:
  - `Assets.xcassets` now exists under `native-mac/XiaomaPlanner/`.
  - `AppIcon.appiconset` is generated from the prior `build/icon.png` horse/calendar icon and is wired into the Xcode project as `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`.
  - `SidebarIcon.imageset` is used by `ContentView.swift` to replace the sidebar `排` placeholder with the actual app icon.
  - Card menu controls hide the default system menu indicator and show only one right-side `chevron.down` symbol.
- Current native sticky-note interaction pass:
  - `TaskCardView.swift` no longer uses the separate left priority panel; priority is now a clickable left color strip on the card.
  - Priority strip colors are intentionally more saturated than note colors: low green, medium yellow, high red.
  - The priority strip is rendered as a full-height pure color layer, with a transparent `Menu` hit area over it so the visual strip remains visible while still clickable.
  - The owner field uses a custom focus style: inactive is light gray, focused is white with an accent stroke.
  - The sidebar module section no longer shows a permanent `新增模块名称` text field; pressing `+` creates a unique `新模块`, `新模块 2`, etc.
  - `AddTaskView.swift` was redesigned to match the sidebar language: app-icon header, light gray background, compact grouped panels, single-chevron menus, and low/medium/high color priority buttons.
- Native data path:

```text
~/Library/Application Support/小马排期/native-planner.json
```

- Native build script:

```bash
./scripts/build-native-mac.sh
```

- Build script behavior:
  - uses project-local `.swift-module-cache`,
  - builds `native-mac/build/Debug/小马排期.app`,
  - ad-hoc signs the Debug app after build,
  - removes `native-mac/build/Debug/小马排期.app` by default so Launchpad does not index an extra app icon.
- To keep the Debug app temporarily for inspection:

```bash
KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh
```

- Native DMG package script:

```bash
./scripts/package-native-mac.sh
```

- Native package script behavior:
  - builds the Release SwiftUI app,
  - ad-hoc signs `native-mac/build/Release/小马排期.app`,
  - creates and verifies `安装包/小马排期-1.1.0-arm64.dmg`,
  - removes both `native-mac/build/Release/小马排期.app` and `native-mac/build/Debug/小马排期.app` after packaging.
- `native-mac/build/` is ignored by git.
- Current native verification:
  - `plutil -lint native-mac/XiaomaPlanner.xcodeproj/project.pbxproj` passed.
  - `python3 -m json.tool` passed for all native asset catalog `Contents.json` files.
  - `./scripts/build-native-mac.sh` passed.
  - `./scripts/build-native-mac.sh` cleaned `native-mac/build/Debug/小马排期.app` after signing.
  - `./scripts/package-native-mac.sh` passed with escalated `hdiutil` access; sandboxed `hdiutil create` previously failed with `设备未配置`.
  - `./scripts/package-native-mac.sh` cleaned Debug and Release `.app` bundles after DMG verification.
  - `hdiutil verify 安装包/小马排期-1.0.1-arm64.dmg` passed.
  - Release app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, and `CFBundleShortVersionString = 1.0.1`.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returns no app bundles after the latest build/package run.
- Current native limitations:
  - no import from the Electron `localStorage` data yet,
  - no drag sorting yet,
  - no production Developer ID signing/notarization,
  - WidgetKit migration remains intentionally lower priority.
- Native density/interaction pass:
  - Recycle bin and other non-current quick views now show a right-header `返回当前周期` button.
  - Sidebar quick-view controls are compact icon buttons, reducing vertical pressure so more modules are visible at the default window size.
  - Personal data controls are icon-only: trash, export, import.
  - Export/import are implemented with native `NSSavePanel` / `NSOpenPanel` and the native JSON data model.
  - The duplicate right-side view chip was removed, and the workspace title/date area was compressed.
  - Summary panel height was increased relative to the metric cards.
  - Task grid card minimum width is now `250`, so default windows can show more cards.
  - Top date selection and add-task start/end dates use a custom larger graphical popover date selector.
  - Date selection closes the popover immediately after picking a date; add-task start date still pushes end date forward when needed.
- Latest native verification before the 1.1.0 package bump:
  - `./scripts/build-native-mac.sh` passed.
  - `./scripts/build-native-mac.sh` cleaned the Debug `.app` bundle after signing.
  - `./scripts/package-native-mac.sh` passed.
  - `./scripts/package-native-mac.sh` verified `安装包/小马排期-1.0.1-arm64.dmg` and cleaned the Debug/Release `.app` bundles.
  - `find native-mac/build -maxdepth 3 -name '*.app' -type d -print` returned empty.

## Native 1.1.0 Developer DMG

Current native developer installer deliverable:

```text
/Users/monarch/Documents/工作快速排期/安装包/小马排期-1.1.0-arm64.dmg
```

Verification result:

- `./scripts/package-native-mac.sh`: passed.
- `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg`: valid checksum.
- Latest rebuild after the field-box fix pass completed at about `2026-06-16 10:48`; DMG size was about `2.5M`.
- Mounted DMG app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, `CFBundleShortVersionString = 1.1.0`.
- `find native-mac/build -maxdepth 3 -name '*.app' -type d -print`: returned empty, so no Debug/Release `.app` bundle is left for Launchpad to index.
- Size note: the native SwiftUI DMG is much smaller than the older Electron DMG because it no longer bundles Electron/Chromium/Node. A few MB is expected for the current native main app.

## Verification Notes

Historical note: the `node --check` and browser preview entries below were for the old Electron renderer. Current mainline verification is native SwiftUI build/package verification through `scripts/build-native-mac.sh` and `scripts/package-native-mac.sh`.

- `node --check src/app.js` passed after the recycle bin/module/date/color feature pass.
- `node --check src/app.js`, `node --check electron/main.cjs`, and `node --check electron/preload.cjs` passed after the rename/drag-sort/icon pass.
- `node --check src/app.js` and `node --check electron/main.cjs` passed after the module/card/widget-registration pass.
- `node --check src/app.js`, `node --check electron/main.cjs`, `node --check electron/preload.cjs`, and `./scripts/check-widget-swift.sh` passed after the 0.1.2 module/widget/card-control pass.
- Browser preview verification for 0.1.2:
  - Sidebar `+` opened the in-app module dialog.
  - Submitting the dialog added a module, and the per-module `改` button renamed it.
  - Module `+` glyph was centered with `display: grid` and `place-items: center`.
  - Card priority rendered as a clickable select.
  - Custom select arrows rendered with wider right padding on priority/status/color controls.
- Date-overlap verification confirmed a cross-month and cross-quarter task appears in both affected months and both affected quarters.
- `./scripts/check-widget-swift.sh` passed after switching Swift module cache to project-local `.swift-module-cache`.
- `./scripts/build-widget.sh` passed after switching Xcode DerivedData to `native/build/DerivedData` and building by the `WorkPlannerWidget` scheme.
- Playwright UI verification was not run because the local Playwright browser binary is not installed in `/Users/monarch/Library/Caches/ms-playwright`; no browser download was performed.
- Local date logic check:
  - `2026-06-16` resolves to week `2026-06-15` through `2026-06-21`.
  - `2026-06-16` resolves to quarter `2026-04-01` through `2026-06-30`.
- Browser preview at `http://127.0.0.1:5178/src/index.html` showed no console errors.
- Quarter summary check showed equal summary client/scroll height, meaning the summary was not clipped.

## Local Dependencies And Tooling

Historical Electron note: the dependency list below is retained only to explain earlier packaging work. Current mainline packaging no longer calls Electron or electron-builder.

- Electron binary:
  - `/Users/monarch/Documents/小马可表情包项目/node_modules/.bin/electron`
  - Installed Electron package version in that project: `42.3.2`.
- electron-builder:
  - `/Users/monarch/Documents/小马可表情包项目/node_modules/.bin/electron-builder`
  - Installed electron-builder package version in that project: `26.8.1`.
- `package.json` scripts point directly at those local binaries.
- The Xiaomake Electron app previously had macOS quarantine metadata. It was fixed with:
  - `xattr -dr com.apple.quarantine /Users/monarch/Documents/小马可表情包项目/node_modules/electron/dist/Electron.app`

## Packaging Notes

Current native macOS packaging command:

```bash
./scripts/package-native-mac.sh
```

Historical Electron packaging notes below are obsolete for `main`; they are kept only for audit trail.

`npm run dist:mac` now runs `scripts/package-mac.cjs`, which:

- Calls the Xiaomake project's local `electron-builder --mac`.
- Copies only current-product `小马排期*.dmg` files from `release/` into root `安装包/` so stale old-name DMGs are not recopied.
- Deletes both `release/mac-arm64/工作快速排期.app` and `release/mac-arm64/小马排期.app` after packaging so Launchpad does not show a duplicate app from the intermediate build folder.

The first sandboxed packaging run reached DMG creation but failed because electron-builder needed to write under:

```text
/Users/monarch/Library/Caches/electron-builder
```

Rerunning `npm run dist:mac` with elevated filesystem permission succeeded.

Current expected macOS installer deliverable:

```text
/Users/monarch/Documents/工作快速排期/安装包/小马排期-0.1.2-arm64.dmg
```

Latest verification result:

- `hdiutil verify 安装包/小马排期-0.1.2-arm64.dmg`: valid checksum.
- Extracted zip app path: `/private/tmp/xiaoma-planner-012-check/小马排期.app`.
- Extracted app contains `Contents/PlugIns/WorkPlannerWidget.appex`.
- Extracted app contains `Contents/Resources/icon.icns`.
- Extracted host app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan`, `CFBundleShortVersionString = 0.1.2`.
- Extracted widget extension Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.widget`, `CFBundleShortVersionString = 0.1.2`, `CFBundleVersion = 3`.
- `codesign --verify --deep --strict --verbose=2 /private/tmp/xiaoma-planner-012-check/小马排期.app`: valid on disk and satisfies its Designated Requirement.
- `release/mac-arm64` contains no `.app` after packaging.
- `安装包/` currently contains `小马排期-0.1.1-arm64.dmg` and `小马排期-0.1.2-arm64.dmg`; use `0.1.2` for the latest install.
- A second rebuild after aligning Xcode `MARKETING_VERSION` was blocked by the tool usage limit. The existing `0.1.2` DMG was already built and verified with host/widget Info.plist version `0.1.2`; the source metadata cleanup does not change the verified package contents.

Previous macOS installer deliverable:

```text
/Users/monarch/Documents/工作快速排期/安装包/工作快速排期-0.1.0-arm64.dmg
```

Intermediate electron-builder DMG output:

```text
/Users/monarch/Documents/工作快速排期/release/工作快速排期-0.1.0-arm64.dmg
```

Verification command:

```bash
hdiutil verify release/工作快速排期-0.1.0-arm64.dmg
```

Verification result: valid checksum.

## Git Hygiene

- `.gitignore` excludes `.DS_Store`, `node_modules/`, and `release/`.
- `.gitignore` also excludes `安装包/`.
- `.gitignore` excludes `native/build/` generated Xcode products.
- `release/` and `安装包/` are intentionally not committed because installer artifacts are large.
- `package-lock.json` exists only as a minimal lockfile generated by electron-builder's dependency install step.
- Always clean both `release/mac-arm64/工作快速排期.app` and `release/mac-arm64/小马排期.app` after mac packaging; these paths can be indexed by Launchpad as duplicate apps.
- Native SwiftUI builds must also leave no `.app` in `native-mac/build/Debug` or `native-mac/build/Release`; `scripts/build-native-mac.sh` and `scripts/package-native-mac.sh` now enforce this cleanup by default.

## Next Useful Steps

- Add file-backed persistence or SQLite if localStorage becomes too limited.
- Continue native macOS UI polish and persistence hardening on top of version `1.1.1`.
