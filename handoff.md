# 小马排期 Handoff

## Current State

- Project path: `/Users/monarch/Documents/工作快速排期`
- App type: local Electron desktop app for macOS and Windows packaging.
- App display name/product name: `小马排期`.
- Current package version: `0.1.1`.
- Frontend stack: plain HTML/CSS/JavaScript, no React/Vite build step.
- Data storage:
  - Tasks: browser `localStorage` key `work-planner-local:v2`.
  - Legacy migration reads `work-planner-local:v1` when v2 is empty.
  - Module presets: browser `localStorage` key `work-planner-local:modules`.
- Current git branch: `main`.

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
  - Task cards with priority, editable module, dates, editable owner, status, editable note, and low-saturation note colors.
  - Task cards can be reordered by dragging the top edge; cards shift live while dragging, and releasing the drag persists the current visual order.
  - Existing task order is initialized by start date once through `work-planner-local:order-version = date-default-v1`; after that, manual drag order is authoritative.
- Bottom-right floating add button opens a quick-add drawer with smooth animation.
- Delete moves tasks to a recycle bin instead of removing them immediately.
- Recycle bin tasks can be restored and are automatically cleaned after 15 days.
- Quarter navigation uses exact calendar quarters, and the summary panel is allowed to expand so quarterly summaries are not clipped.

## macOS Desktop Widget Prep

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

- Current medium widget data model:
  - title: `本周便签`
  - subtitle: short Monday-Sunday week range
  - notes: up to 8 current-week non-deleted tasks
  - each note includes task id, title, module, status, note, noteColor, start/end, `dateLabel`, and `openUrl`
- Default widget display contract:
  - supports small, medium, and large macOS widget sizes
  - medium size shows at least three task cards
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
  - `electron/main.cjs` now calls `/usr/bin/pluginkit -a <embedded appex>` and `/usr/bin/pluginkit -e use -i com.local.workplanner.widget` on packaged mac app startup.
  - Version was bumped to `0.1.1`, Widget extension `CFBundleVersion` to `2`, and mac `extendInfo` now explicitly sets `CFBundleDisplayName`/`CFBundleName` to `小马排期` to refresh the widget gallery name.
  - Widget sample data now contains multiple tasks; the large widget lays tasks out as two columns of smaller cards.
  - If the widget still does not appear after installing the DMG into `/Applications` and launching the app once, the remaining likely blockers are macOS extension registration cache or the need for proper Developer ID signing/App Group configuration.
- Browser preview verification:
  - Data buttons showed `回收站`, `导出`, `导入`.
  - Utility buttons showed `当前周期`, `过往任务`, `已完成`.
  - A sage-colored task card rendered as `rgb(237, 245, 237)`.
  - Changing start date to `2026-06-30` synced due date and due-date min to `2026-06-30`.

## Xcode Status

- `xcodebuild -version` now reports Xcode 26.5 build 17F42.
- Xcode license has been accepted, and git/build tools work again.

## Verification Notes

- `node --check src/app.js` passed after the recycle bin/module/date/color feature pass.
- `node --check src/app.js`, `node --check electron/main.cjs`, and `node --check electron/preload.cjs` passed after the rename/drag-sort/icon pass.
- `node --check src/app.js` and `node --check electron/main.cjs` passed after the module/card/widget-registration pass.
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

This project intentionally reuses the already installed Electron toolchain from the neighboring Xiaomake project to avoid another Electron binary download.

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

Mac packaging command:

```bash
npm run dist:mac
```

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
/Users/monarch/Documents/工作快速排期/安装包/小马排期-0.1.1-arm64.dmg
```

Latest verification result:

- `hdiutil verify 安装包/小马排期-0.1.1-arm64.dmg`: valid checksum.
- Extracted zip app path: `/tmp/xiaoma-planner-zip-check/小马排期.app`.
- Extracted app contains `Contents/PlugIns/WorkPlannerWidget.appex`.
- Extracted app contains `Contents/Resources/icon.icns`.
- Extracted `app.asar` contains `src/assets/app-icon.png`.
- Extracted host app Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleShortVersionString = 0.1.1`.
- Extracted widget extension Info.plist reports `CFBundleDisplayName = 小马排期`, `CFBundleName = 小马排期`, `CFBundleShortVersionString = 0.1.1`, `CFBundleVersion = 2`.
- `codesign --verify --deep --strict --verbose=2 /tmp/xiaoma-planner-zip-check/小马排期.app`: valid on disk and satisfies its Designated Requirement.
- `release/mac-arm64` contains no `.app` after packaging.
- `安装包/` currently contains only `小马排期-0.1.1-arm64.dmg`.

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

## Next Useful Steps

- Add file-backed persistence or SQLite if localStorage becomes too limited.
- Build and verify the Windows NSIS installer with `npm run dist:win`.
