# Seqra macOS Motion Implementation Plan

Last updated: 2026-07-28

## Goal

Make the Seqra macOS app feel smooth, responsive, and mature without becoming flashy. The motion language should support focus, scanning, task editing, and daily planning. It should feel native to macOS: quick, quiet, tactile, and predictable.

This plan is intended as a durable handoff document so the motion work can continue after context compaction, machine changes, or a future implementation pass.

## References

- Local motion entry point: `native-mac/Seqra/SeqraMotion.swift`
- Core macOS shell: `native-mac/Seqra/AppShell.swift`
- Shared components: `native-mac/Seqra/SeqraComponents.swift`
- Sidebar candidates: `native-mac/Seqra/SidebarView.swift`, `native-mac/Seqra/SeqraSidebarView.swift`
- Task row candidates: `native-mac/Seqra/TaskRow.swift`
- Sheet candidates: `native-mac/Seqra/TaskEditSheet.swift`, `native-mac/Seqra/TaskCreationSheet.swift`
- Router candidates: `native-mac/Seqra/WorkspaceRouterView.swift`, `native-mac/Seqra/RouteWorkspaceView.swift`
- Product/UI spec: `docs/seqra-2.0-macos-ui-spec.md`

External references reviewed:

- Open Island: https://github.com/Octane0411/open-vibe-island
- Open Island `OverlayPanelController.swift`: https://github.com/Octane0411/open-vibe-island/raw/refs/heads/main/Sources/OpenIslandApp/OverlayPanelController.swift
- Atoll: https://github.com/Ebullioscopic/Atoll
- Boring Notch: https://github.com/TheBoredTeam/boring.notch
- NavigationStack: https://github.com/indieSoftware/NavigationStack
- SwiftUI spring examples: https://github.com/GetStream/swiftui-spring-animations

## Motion Principles

1. Keep motion semantic.
   Do not scatter raw `.easeOut(duration:)` and `.spring(...)` values across views. Route common behavior through `SeqraMotion`.

2. Prefer state-driven SwiftUI animation.
   Use `withAnimation(SeqraMotion.x)` around state changes and `.animation(SeqraMotion.x, value:)` for view-local transitions.

3. Avoid mixed animation systems.
   If AppKit is involved, keep the window/panel frame stable when possible and animate visual content inside SwiftUI. Open Island explicitly avoids mixing AppKit frame animation with SwiftUI spring animation because it causes visible timing mismatch.

4. Keep motion small.
   For Seqra, most interactions should be 0.10s to 0.28s. Use light spring bounce only for press, selection, and sheet reveal. Avoid large scale, overshoot, rotation, or playful bounce.

5. Respect reduced motion.
   Every shared animation token must degrade through `AppSettings.reduceMotion`.

6. Animate layout intentionally.
   Use `matchedGeometryEffect` only where continuity matters: sidebar selection, row-to-detail continuity, selected workspace indicators. Do not use it as decoration.

7. Make hover feel stable.
   Hover reveal should have a small delay or grace period where needed, especially for narrow targets. Avoid flicker when the pointer crosses row edges.

## Step 1: Upgrade `SeqraMotion`

File:

- `native-mac/Seqra/SeqraMotion.swift`

Current state:

- Existing tokens: `selection`, `press`, `hover`, `reveal`, `popover`, `collapse`, `actionRevealDelay`, `grid`.
- This is a good base, but the names are still incomplete for page, sheet, list, and detail transitions.

Add or refine semantic tokens:

- `instant`: tiny state corrections, focus ring changes.
- `hover`: hover background/action reveal.
- `press`: button compression and release.
- `selection`: sidebar/task selection background movement.
- `page`: workspace route transition.
- `sheet`: task creation/edit sheet presentation.
- `detail`: task row to context panel/detail changes.
- `listChange`: task insert/remove/reorder.
- `completion`: checkbox and progress feedback.

Suggested timing direction:

```swift
enum SeqraMotion {
    private static var reduce: Bool { AppSettings.reduceMotion }

    static var instant: Animation? {
        reduce ? .easeOut(duration: 0.04) : .easeOut(duration: 0.08)
    }

    static var hover: Animation? {
        reduce ? .easeOut(duration: 0.06) : .easeOut(duration: 0.14)
    }

    static var press: Animation? {
        reduce ? .easeOut(duration: 0.05) : .spring(duration: 0.16, bounce: 0.12)
    }

    static var selection: Animation? {
        reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.22, bounce: 0.08)
    }

    static var page: Animation? {
        reduce ? .easeOut(duration: 0.10) : .spring(duration: 0.28, bounce: 0.06)
    }

    static var sheet: Animation? {
        reduce ? .easeOut(duration: 0.10) : .spring(duration: 0.24, bounce: 0.10)
    }

    static var listChange: Animation? {
        reduce ? .easeOut(duration: 0.08) : .spring(duration: 0.20, bounce: 0.05)
    }
}
```

Implementation notes:

- Preserve existing API names if they are already used widely.
- Add new names first, then gradually migrate call sites.
- Avoid breaking existing reduce-motion behavior.

Acceptance:

- Common interaction animation constants live in one file.
- Existing build still compiles.
- No obvious raw animation constants remain in high-traffic UI views unless they are one-off and justified.

## Step 2: Create Shared Interaction Styles

Likely files:

- `native-mac/Seqra/SeqraComponents.swift`
- Or a new focused file: `native-mac/Seqra/SeqraInteractionStyles.swift`

Add shared building blocks:

1. `PressableButtonStyle`
   - Applies subtle scale compression on press.
   - Optional opacity or shadow tightening.
   - Uses `SeqraMotion.press`.
   - Target scale: `0.985` for normal buttons, `0.975` only for large tactile controls.

2. `HoverableRowStyle` or `HoverableRowModifier`
   - Applies row hover background.
   - Reveals trailing actions.
   - Optionally offsets row content by 1pt or changes border opacity.
   - Uses `SeqraMotion.hover`.

3. `SelectionBackground`
   - Reusable rounded selection fill/stroke.
   - Supports `matchedGeometryEffect` via caller-provided namespace where useful.
   - Used by sidebar and possibly segmented controls.

4. `MotionAwareTransition`
   - Small helper transitions for common entry/exit:
     - `.opacity`
     - `.move(edge: .bottom).combined(with: .opacity)`
     - `.scale(scale: 0.98).combined(with: .opacity)`

Acceptance:

- Repeated hover/press logic is not duplicated across rows and buttons.
- Buttons and rows feel consistent across Sidebar, Task list, and Context Panel.
- Reduced motion still works through `SeqraMotion`.

## Step 3: Sidebar Selection Polish

Likely files:

- `native-mac/Seqra/SidebarView.swift`
- `native-mac/Seqra/SeqraSidebarView.swift`
- `native-mac/Seqra/WorkspaceRouterView.swift` if route state lives there

Interaction target:

- Selection should glide between sidebar items.
- Hover should be visible but quieter than selected state.
- Icon/text color should animate with selection.
- No large movement, no bouncing panel.

Implementation approach:

- Add `@Namespace private var selectionNamespace` at the sidebar container level.
- Render selected background as a single matched geometry element.
- Wrap route changes in `withAnimation(SeqraMotion.selection)`.
- Use `.animation(SeqraMotion.hover, value: isHovered)` for hover-only states.

Acceptance:

- Clicking between sidebar items feels continuous.
- Hover does not flicker when moving quickly down the sidebar.
- Selected state remains clear in light and dark themes.

## Step 4: Task Row Microinteractions

Likely file:

- `native-mac/Seqra/TaskRow.swift`

Interaction target:

- Rows should respond to hover, press, completion, and action reveal.
- This is probably the highest-impact polish area for Seqra.

Implementation approach:

- Add hover tracking per row with `@State private var isHovered`.
- Use shared `HoverableRowModifier`.
- Reveal trailing quick actions on hover with opacity and small x-offset.
- Apply `PressableButtonStyle` to row buttons.
- Animate checkbox/progress changes with `SeqraMotion.completion` or `SeqraMotion.listChange`.
- For delete/archive/remove, use asymmetric transition:
  - insertion: opacity + slight y movement
  - removal: opacity + slight x/y movement

Acceptance:

- Hovering a row makes available actions legible without visual noise.
- Completing a task gives immediate feedback but does not delay the workflow.
- List changes do not jump abruptly.

## Step 5: Task Edit and Creation Sheets

Likely files:

- `native-mac/Seqra/TaskEditSheet.swift`
- `native-mac/Seqra/TaskCreationSheet.swift`

Interaction target:

- Sheets should feel like a calm focus surface.
- Opening should be fast and soft.
- Controls inside the sheet should use the same press/hover language as the rest of the app.

Implementation approach:

- Use an entry transition based on opacity + slight vertical offset + optional `scaleEffect(0.985)`.
- Animate validation/error/helper text with opacity + y-offset.
- Avoid spring bounce on large sheet containers beyond subtle settling.
- Use `SeqraMotion.sheet`.

Acceptance:

- Opening and closing a task sheet feels responsive.
- Form feedback appears without layout jump.
- Keyboard workflow remains unaffected.

## Step 6: Workspace Route Transitions

Likely files:

- `native-mac/Seqra/WorkspaceRouterView.swift`
- `native-mac/Seqra/RouteWorkspaceView.swift`
- `native-mac/Seqra/AppShell.swift`

Interaction target:

- Switching between Today, Task, Cycle, Space, Data, Trash, and Settings should feel intentional.
- The three-column shell should remain stable; animate content, not the entire app frame.

Implementation approach:

- Keep `AppShell` structure stable.
- Add route-level transition inside the workspace area only.
- Use `SeqraMotion.page`.
- Prefer opacity + 4-8pt horizontal/vertical movement.
- If theme changes currently rely on `.id(theme.presetID)`, do not accidentally animate full theme rebuilds unless intentionally tested.

Acceptance:

- Route changes have continuity without feeling slow.
- Sidebar and context panel do not jitter.
- Theme switching does not produce odd animated flashes.

## Step 7: Context Panel Detail Continuity

Likely files:

- `native-mac/Seqra/ContextPanelView.swift`
- `native-mac/Seqra/TaskPage.swift`
- `native-mac/Seqra/TaskRow.swift`

Interaction target:

- Selecting a task should make the right panel feel connected to the selected row.
- Detail content should update smoothly without visual confusion.

Implementation approach:

- Start with simple opacity/content transition.
- If stable IDs are available, consider `matchedGeometryEffect` for:
  - selected task title
  - status chip
  - progress indicator
- Keep matched geometry scoped and optional. It should not complicate data flow.

Acceptance:

- Rapidly selecting different tasks does not create animation backlog.
- The detail panel feels responsive even on repeated clicks.
- No layout overlap or clipped text during transition.

## Step 8: Hover Grace and Interaction Timing

Likely files:

- Shared modifier file, or row/sidebar files directly if scope stays small.

Interaction target:

- Prevent hover flicker on rows, sidebars, and reveal controls.

Implementation approach:

- For simple row hover, direct `onHover` is enough.
- For narrow hover zones or delayed action reveal, add:
  - reveal delay around `0.08s` to `0.12s`
  - cancel grace around `0.08s` to `0.10s`
- Keep timers local and cancel them on disappear.

Acceptance:

- Moving the pointer quickly across task rows does not create noisy flashing.
- Quick actions appear predictably.

## Step 9: Verification Checklist

Run after implementation:

1. Build the macOS app in Xcode or via the existing project build command.
2. Manually test:
   - Sidebar route selection.
   - Task row hover and quick actions.
   - Task completion.
   - Task edit sheet open/close.
   - Workspace route changes.
   - Context panel updates.
   - Light and dark themes.
   - Reduced motion setting.
3. Watch for:
   - Layout jumps.
   - Text overlap.
   - Hover flicker.
   - Animation backlog on rapid clicking.
   - Theme rebuild flashing.
   - AppKit/SwiftUI timing mismatch.

Optional if practical:

- Record short before/after clips for the four main surfaces.
- Add lightweight UI screenshots to `docs/screenshots/` for future comparison.

## Suggested Implementation Order

1. Upgrade `SeqraMotion` semantic tokens.
2. Add shared `HoverableRowStyle`, `PressableButtonStyle`, and `SelectionBackground`.
3. Polish Sidebar selection and hover.
4. Polish TaskRow hover, press, action reveal, and completion feedback.
5. Polish TaskEditSheet and TaskCreationSheet transitions.
6. Polish WorkspaceRouterView route transitions.
7. Add ContextPanelView detail continuity if the first six steps feel stable.
8. Run verification checklist and tune timings.

## Definition of Done

- Seqra has a central motion language in `SeqraMotion`.
- Common interaction states are shared across components.
- Sidebar, TaskRow, TaskEditSheet, and WorkspaceRouterView have visible polish.
- Reduced motion is respected.
- Motion feels calm, fast, and native, not decorative.
- No major route, row, or sheet interaction feels abrupt.

