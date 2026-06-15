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
