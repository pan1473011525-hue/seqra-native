# Legacy: Electron & WidgetKit History

This file archives historical development notes from the Electron + WidgetKit era.
The current `main` branch is native SwiftUI macOS only.
These notes are preserved for audit trail but no longer apply to current development.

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
  - Interactive controls remain `no-drag`, but the empty left sidebar area and data-control area are now draggable.
- Week/month/quarter switching now defaults to Monday-first weeks, calendar months, and calendar quarters.
- The quick-add priority dropdown default is now `普通`, and the submit state resets only after a successful submission.
- The recycle bin auto-delete was shortened from 30 days to 15 days and uses a UTC-midnight boundary.
- Reordering now shifts immediate neighbors live while dragging, and the visual gap follows the pointer.
- The sidebar module `edit` button (pencil icon) was replaced by a `+` button that opens an in-app module dialog.
- The in-app module dialog supports creating and renaming modules.
- Card drag-sort initialization now writes `work-planner-local:order-version = date-default-v1` only once; subsequent manual drags persist directly via `work-planner-local:order`.
- `scripts/check-widget-swift.sh` now uses a project-local Swift module cache.
- `scripts/build-widget.sh` now writes Xcode DerivedData into `native/build/DerivedData` instead of a system path, removing the risk of stale system artifacts.
- `scripts/build-widget.sh` uses the Xcode scheme `WorkPlannerWidget` to build, ensuring the correct target even if the project has extras.
- `package.json` no longer includes a `homepage` field, avoiding import resolution issues.
- `scripts/package-mac.cjs` now deletes the `release` folder app bundles after DMG creation.
- Windows Server support documentation and helper scripts added under `server/`.
- The `node --check` and browser preview verification baseline continues to pass.

## Quick-Add Restructure

- The floating quick-add button now uses a smooth animation that avoids large layout jumps, reducing visual discomfort.
- The add-task drawer now contains a complete quick-add card that mirrors the form layout: priority, title, module, start/end dates, owner, status, note color, and note.
- The add-task drawer now includes a cancel button alongside the submit button.

## Module/Date/Card Control Pass

- The date picker popover:
  - shows a custom Monday-first calendar grid.
  - includes previous/next month arrows, month name, and year.
  - marks the currently selected date with a solid circle.
  - marks today with an outline circle.
  - keeps the task-list date chips fully interactive and distinguishable.
- Card controls:
  - priority is now a select dropdown rendered as a low-saturation color strip with a dropdown arrow.
  - module is now a searchable select dropdown.
  - status is now a clickable select.
  - color is a clickable select rendered as a low-saturation color strip with matching color arrow.
  - owner is an inline text field with placeholder `添加执行人`.
- The `data-control` column height now participates in the main scroll, reducing the perma-blank area above the module list.
- App width was increased from 880px to 1080px to support the denser card controls.

## Recycle Bin / Module / Date / Color Feature Pass

- Added recycle bin functionality with restore and permanent delete.
- Tasks restored from recycle bin maintain their original module assignments.
- Permanent delete immediately removes a task.
- Added module rename functionality.
- `app.js` now uses a color list with matching low-saturation hex codes for 19 note/note-background colors:
  - `红`, `橙`, `黄`, `绿`, `青`, `蓝`, `紫`, `粉`, `棕`, `灰`, `浅红`, `浅橙`, `浅黄`, `浅绿`, `浅青`, `浅蓝`, `浅紫`, `浅粉`, `浅棕`.
- Color list items include the color label and its associated low-saturation hex value.
- The color select dropdown renders each option with a matching background color.
- Priority and status fields now display their current values with matching background color.
- `formatDateRange` properly handles year-only and year-month-only date values.
- Task `id` is now stable and assigned at task creation.

## Rename / Drag-Sort / Icon Pass

- Renamed project from `工作快速排期` to `小马排期`.
- Added application icon `build/icon.png` and wired it into the Electron packaging.
- Changed `package.json` `appId` to `com.local.xiaomaplan`.
- Drag-sort now reorders cards visually live as they are dragged.
- Card header now includes priority, date range, and module name.
- Card footer now includes owner, status, and note indicator.
- The card priority strip now renders as a full-height strip on the left edge instead of a top bar.

## Module / Card / Widget Registration Pass

- `electron-builder` now signs and notarises only the Electron.app and helper; the embedded WidgetKit extension is excluded.
- WidgetKit source is now under `native/WorkPlannerWidget/`.
- `scripts/check-widget-swift.sh` type-checks the widget with the macOS SDK.
- `scripts/build-widget.sh` ad-hoc signs the `.appex` and copies it into the Electron packaging.
- `package.json` includes `extraFiles` for the `.appex`.

## Initial Electron Pass

- Created `electron/main.cjs` and `electron/preload.cjs`.
- Created `scripts/package-mac.cjs`.
- Created `scripts/check-widget-swift.sh`, `scripts/build-widget.sh`.
- Updated `package.json` with electron-builder config and widget build integration.
- Renamed product to `小马排期`.
- First successful mac packaging produced `安装包/小马排期-0.1.0-arm64.dmg`.

## Native UI Pass (First SwiftUI Slice)

- Created `native-mac/XiaomaPlanner/` project with:
  - `XiaomaPlannerApp.swift`
  - `PlannerModels.swift`
  - `PlannerStore.swift`
  - `ContentView.swift`
  - `TaskCardView.swift`
  - `AddTaskView.swift`
- Created `scripts/build-native-mac.sh`.
- Created `scripts/package-native-mac.sh`.
- Native app slice implemented:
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
- Native data path: `~/Library/Application Support/小马排期/native-planner.json`.
- Build: `./scripts/build-native-mac.sh`.
- Package: `./scripts/package-native-mac.sh`.
- Verification: `xcodebuild -project native-mac/XiaomaPlanner.xcodeproj -scheme XiaomaPlanner -configuration Debug build -derivedDataPath native-mac/build -UseModernBuildSystem=YES CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO`.
- DMG verification: `hdiutil verify 安装包/小马排期-1.0.1-arm64.dmg` passed.
- Release app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleIdentifier = com.local.xiaomaplan.native`, `CFBundleShortVersionString = 1.0.1`.

## Native 1.1.0 Publish Pass

- Version bumped to `1.1.0` in project, Xcode project, and DMG packaging script.
- User-facing installer: `安装包/小马排期-1.1.0-arm64.dmg`.
- Build verified: `./scripts/build-native-mac.sh` passed.
- Package verified: `./scripts/package-native-mac.sh` passed.
- DMG verified: `hdiutil verify 安装包/小马排期-1.1.0-arm64.dmg` passed.
- No leftover app bundles in `native-mac/build/`.
- Source files: `XiaomaPlannerApp.swift`, `PlannerModels.swift`, `PlannerStore.swift`, `ContentView.swift`, `TaskCardView.swift`, `AddTaskView.swift`.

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
