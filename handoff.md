# 小马排期 Handoff

## Current State

- Project path: `/Users/monarch/Documents/工作快速排期`
- Native SwiftUI macOS app using SwiftUI + AppKit. The previous Electron build has been fully retired (archived in `docs/legacy-electron-and-widget.md`).
- App display name/product name: `小马排期`.
- Current package version: `1.1.2`.
- Latest DMG: `安装包/小马排期-1.1.2-arm64.dmg`
- Product design context: `PRODUCT.md`.
- Data storage:
  - Native macOS source of truth: SQLite at `~/Library/Application Support/小马排期/xiaoma-planner.sqlite`.
  - Data path: `UI -> PlannerStore -> PlannerRepository -> SQLitePlannerRepository -> xiaoma-planner.sqlite`.
  - `LegacyJSONPlannerRepository` remains for old JSON migration, import/export, and startup fallback.
  - Legacy JSON file remains `~/Library/Application Support/小马排期/native-planner.json`; do not delete it during data-layer work.
- Current git branch: `main`.
- Phase 3 LAN server: Node.js + Express on `0.0.0.0:3100` (read-only API only, no auth, no sync yet).
- Key design docs: `docs/SYNC_DESIGN.md`, `docs/server-security.md`, `docs/backup-restore.md`.
- Legacy history archived in: `docs/legacy-electron-and-widget.md`.

## Native macOS 1.1.2 Focus Polish - 2026-06-23

- Bumped native macOS version metadata and packaging script to `1.1.2`.
- Fixed startup focus behavior on default task cards:
  - The `负责人` field now renders as a non-editing display pill until the user clicks it.
  - Clicking `负责人` switches that field into a TextField and focuses it.
  - Submitting, clicking outside, or receiving updated task data exits owner editing mode.
  - This prevents macOS from automatically selecting the first card's owner text when the app opens.
- This pass does not change SQLite schema, PlannerStore data flow, JSON import/export, Windows Tauri code, or task data.

## Latest Data Layer Pass - 2026-06-18

- Phase 1 SQLite storage has been merged into `main`:
  - `before-sqlite-storage-merge -> 260273f`
  - `phase1-sqlite-storage-ready -> 255bed1`
  - `phase1-sqlite-storage-merged -> 0859242`
- Phase 2 first small step was on branch `phase2/sqlite-backup` (merged).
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