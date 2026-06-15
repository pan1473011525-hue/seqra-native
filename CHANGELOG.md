# Changelog

## 0.1.0 - 2026-06-15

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
