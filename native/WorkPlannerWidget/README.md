# WorkPlannerWidget

Native macOS WidgetKit source for the desktop widget.

## Current Purpose

This folder contains the WidgetKit implementation that should be embedded as a macOS widget extension once the native Xcode packaging target is wired into the Electron build.

The Electron app already writes widget data to:

```text
~/Library/Application Support/work-planner-local/widget/week-notes.json
```

The widget source prefers an App Group container when a paid Apple Developer account / App Group is configured, and falls back to the development Application Support path for local testing.

## Widget Contract

- Default family: medium.
- Title: `本周便签`.
- Rows: up to 8 current-week tasks.
- Row display: task title plus execution date.
- Tap behavior: opens `workplanner://task/<id>`.

## Next Integration Step

Create an Xcode app extension target from these sources, set the bundle id to `com.local.workplanner.widget`, and embed the produced `.appex` under the Electron app bundle at:

```text
工作快速排期.app/Contents/PlugIns/WorkPlannerWidget.appex
```

For distribution, configure signing and the App Group:

```text
group.com.local.workplanner
```
