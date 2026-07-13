# Android UI Fidelity Review — Current HEAD

## Current Baseline

- Branch: `feature/android-phase2`
- Current HEAD: `731ba65d fix(android): adapt liquid bars across window sizes`
- Previous report baseline: `71303448 style(android): align visual system with ios`
- Previous report file: `docs/android-ui-fidelity-review-phase2.md`

Tracked files are clean. Existing untracked docs and `reasonix.toml` are intentionally untouched.

## Why Previous Review Was Stale

The previous report predates the following implementations and therefore its conclusions cannot be copied forward without revalidation:

- floating and collapsible Liquid Bar;
- shared Summary Liquid Action Bar;
- Today DailyPlacement and swipe removal;
- responsive Window Size Class and design tokens;
- Phase 2.1 connection state;
- Phase 2.2 DailyPlacement sync;
- Phase 2.3 QR pairing and profile management.

This document only revalidates current UI fidelity. Responsive sizing is recorded as implementation context, not mixed into Fidelity P0/P1 conclusions.

## P0 Revalidation

### Liquid Bar

Previous result: P0, Android appeared as a wide Material-style bottom navigation surface without collapse.

Current implementation:

- `SeqraNavHost.kt` has no `Scaffold.bottomBar`.
- The root content uses a transparent `Scaffold`; the navigation bar is an overlay `SeqraLiquidTabBar`.
- `SeqraLiquidTabBar` delegates to the shared `SeqraLiquidBar` shell.
- The shell has expanded capsule and collapsed circular states, scroll direction handling, animation, stroke, surface and shadow.
- The current route exposes the four main tabs through the floating overlay.
- `SummaryScreen` uses `SeqraSummaryActionBar`, which delegates to the same `SeqraLiquidBar` shell.
- The expanded bar has responsive max width; the compact/medium/expanded values are centralized in `SeqraResponsive.kt`.

Current status: **RESOLVED**

The old P0 must not remain in the current P0 list. A `Scaffold` still exists for page content, but there is no production `bottomBar`, full-width Material navigation container, `NavigationBar`, or `NavigationBarItem`.

### Today Remove Action

Previous result: P0, every Today card showed a persistent “从今日移除” button.

Current implementation:

- Routed `TodayScreen` wraps each `SeqraTaskCard` in `SeqraSwipeActionRow`.
- The normal card body contains no persistent remove text button.
- Removal is invoked by the swipe action callback.
- Up/down reorder controls remain visible as separate controls.
- Add-to-Today remains a sheet action and does not change the default card state.

Current status: **RESOLVED**

The current default Today state is TaskCard plus reorder controls; removal is hidden until swipe. The old explicit remove action is not present in the current Today route.

## Current Material Residue

Classification uses current routed UI and final visible appearance, not imports alone.

| API / location | Classification | Current fidelity judgment |
|---|---|---|
| `SeqraNavHost` page `Scaffold` | B | Layout host only; transparent and no bottom navigation container. |
| `SeqraLiquidTabBar`, `SeqraSummaryActionBar` | B | Seqra-owned visuals; shared Flat Glass shell. |
| `SeqraSegmentedControl`, `SeqraCapsuleButton`, `SeqraCircleIconButton` | B | Seqra-owned wrappers and visual surfaces, not default Material buttons/chips. |
| `SeqraCompactPopover` | B | Seqra-owned popup surface; Dashboard completion trigger is anchor-bound. |
| `AlertDialog` in Dashboard/Todo search | A/C | System dialog shell for text search; internal action controls are Seqra capsules. Not a bottom/navigation residue. |
| `ModalBottomSheet` in Today Add sheet | A | System sheet container; content uses Seqra search/surface/capsule controls. Residual platform sheet styling remains P1 if strict iOS parity is required. |
| `OutlinedTextField` in Editor/Detail | A | Current routed form input; visually still Material input treatment. P1 for full fidelity, not a P0 shell issue. |
| `ExposedDropdownMenuBox` / `DropdownMenuItem` in Editor | A | Current routed form picker; Material menu treatment remains visible. P1. |
| `FilterChip` in Editor/Detail | A | Current routed quick-edit/form controls; visible Material chip treatment remains. P1. |
| `TextButton` / `OutlinedButton` in Editor date and save flows | A | Current routed form controls; visible Material button treatment remains. P1. |
| `FilterChip`, old button code in `ui/board/BoardScreen.kt` | D | Legacy dead code; not referenced by `SeqraNavHost`. Not a current production residue. |
| `SeqraTopBar` | B | Custom Row-based Seqra component; no `TopAppBar` implementation in the component itself. Its typography/spacing may still differ from iOS. |
| `SeqraSurface` / `SeqraTaskCard` | B | Seqra-owned surface and card composition; no Material Card is used by current TaskCard. |

## Dashboard

- Liquid Bar: **RESOLVED** through routed overlay and shared collapsible shell.
- Header: **PARTIAL**. Search, sort and add are Seqra circle icon buttons, but the header remains content-adaptive rather than an iOS fixed-height shell.
- Period selector: **RESOLVED**. Uses `SeqraSegmentedControl`, not `FilterChip`.
- Completion popover: **RESOLVED**. Uses `SeqraCompactPopover` with trigger bounds and right-aligned placement.
- Sort popover: **RESOLVED** at component level. Uses Seqra popover/capsule controls; further anchor-specific visual tuning is not reclassified as P0.
- Empty state: **RESOLVED** at structure level. Uses `SeqraEmptyState` with icon, title and supporting message.

## Today

- Default card density: **PARTIAL**. TaskCard, swipe row and reorder controls are structurally aligned; exact compact density remains responsive/visual validation work.
- Remove hidden by default: **RESOLVED**.
- Date bar: **RESOLVED** at component language level. Uses `SeqraDateBar`, `SeqraSurface` and Seqra circle controls.
- Add control: **RESOLVED** at button vocabulary level; Add sheet remains a system sheet.
- Reorder controls: **RESOLVED** as explicit up/down controls with accessible descriptions.
- Sync status: **PARTIAL**. Existing status text/retry action remains functional, but strict iOS header wrapping and density need visual confirmation.
- Empty state: **RESOLVED** at structure level through `SeqraEmptyState`.

## Todo

- Filter controls: **RESOLVED** at visual component level through `SeqraSegmentedControl`.
- Sort popover: **RESOLVED** at visual component level through `SeqraCompactPopover` and capsules.
- Empty state: **RESOLVED** through `SeqraEmptyState`.
- Deadline grouping and title/count hierarchy: **PARTIAL**. Current structure is correct, but exact typography remains a P2/P1 visual tuning item rather than a product-structure defect.

## Summary

- Segmented control: **RESOLVED** through `SeqraSegmentedControl`.
- Period navigation: **RESOLVED** through `SeqraCircleIconButton` and custom controls.
- Stats layout: **PARTIAL**. Current responsive layout uses six columns in Expanded and three columns/two rows in Compact; this is intentional responsive behavior, but not identical to the iOS single-row layout on every width.
- Bottom action bar: **RESOLVED**. `SeqraSummaryActionBar` reuses `SeqraLiquidBar`, supports collapse and contains the two copy actions.
- Collapse behavior: **RESOLVED** through the shared liquid controller and scroll effect.
- Empty state: **RESOLVED** through `SeqraEmptyState`.

## Settings

- Grouped section: **PARTIAL**. Sections use Seqra surfaces and grouped rows, but the exact iOS inset-grouped list geometry is not identical.
- Row divider: **RESOLVED**. Current Settings rows use the Seqra divider treatment beginning after the icon region.
- Action buttons: **RESOLVED** at main Settings route level through Seqra capsules.
- Paired computer card: **PARTIAL**. Current profile/connection card and pairing flow are present; exact icon and iOS grouped-card geometry differ.
- Pairing dialogs: **RESOLVED** at component structure level. QR/manual flows use Seqra surfaces, confirmation state and responsive dialog max width; camera permission remains a system permission surface.

## TaskCard

- Background composition: **RESOLVED**. Current `SeqraTaskCard` uses `SeqraSurface` with base surface, note wash, accent stroke and subtle shadow rather than a Material Card with a single note color.
- Elevation: **RESOLVED** at component ownership level; shadow is controlled by `SeqraSurface`.
- Status pill: **RESOLVED** structurally; status dot, semantic color and capsule treatment are Seqra-owned.
- Metadata icons: **PARTIAL**. Current Material icons are semantically aligned but not SF Symbols-equivalent; this is a P2 visual detail.

## Resolved Since 71303448

- Bottom navigation is no longer a full-width Material-style bottom bar.
- Liquid Bar collapse/expand is implemented.
- Summary action bar shares the Liquid Bar shell.
- Today remove action is swipe-only and hidden by default.
- Dashboard/Todo/Summary controls use Seqra segmented/capsule/popover components.
- Today date bar and empty states use Seqra components.
- TaskCard uses composed Seqra surface material.
- Responsive Window Size Class and page sizing tokens are now centralized.
- QR pairing and paired profile UI are present in Settings.

## Still Present

Current production fidelity gaps:

- **P1**: Today Add sheet still uses the platform `ModalBottomSheet` shell; strict iOS sheet parity is not verified.
- **P1**: Editor/Detail routed forms still visibly use Material `OutlinedTextField`, `FilterChip`, `TextButton`, `OutlinedButton` and `DropdownMenu`.
- **P1**: Settings grouped card geometry and paired computer icon do not fully match iOS.
- **P1**: Dashboard/Today header height and wrapping are not yet screenshot-verified against the iOS fixed header rhythm.
- **P1**: Summary Compact statistics intentionally use two rows rather than the iOS single-row layout; verify against the target device before changing it.

## Legacy Dead Code

- `android/app/src/main/java/com/seqra/mobile/ui/board/BoardScreen.kt` remains a legacy shell with old Material `FilterChip` and placeholder behavior.
- It is not referenced by `SeqraNavHost` and does not affect current Dashboard/Todo/Today/Summary/Settings routes.
- Status: **LEGACY DEAD CODE**. Keep outside this review's production P0/P1 count; clean in a separate phase.

## Recommended Fix Order

1. **P1**: Replace or wrap routed Editor/Detail Material form controls with Seqra field, menu and capsule vocabulary.
2. **P1**: Decide whether Today Add sheet needs a Seqra-owned shell for strict iOS parity; preserve existing add behavior.
3. **P1**: Visually compare Settings grouped geometry and paired-card icon against iOS.
4. **P1**: Capture Dashboard/Today/Summary header and Summary Compact statistics on phone and tablet before changing layout.
5. **P2**: Replace remaining TaskCard/Settings metadata Material icons with closer semantic equivalents and tune line-height/shadow details.

The resolved Liquid Bar and Today swipe-removal findings should not be reopened as P0 items.
