---
target: native-mac/XiaomaPlanner
total_score: 24
p0_count: 0
p1_count: 2
timestamp: 2026-06-16T01-39-34Z
slug: native-mac-xiaomaplanner
---
# Native macOS Xiaoma Planner UI Critique

## Design Health Score

| # | Heuristic | Score | Key Issue |
|---|-----------|-------|-----------|
| 1 | Visibility of System Status | 3 | Active sidebar/module/date states are clear, but save/delete feedback is quiet. |
| 2 | Match System / Real World | 3 | The planner vocabulary is natural; some controls still feel like web form fields inside notes. |
| 3 | User Control and Freedom | 3 | Recycle bin and date escape paths exist; destructive actions could use clearer recovery affordance. |
| 4 | Consistency and Standards | 3 | Sidebar and card vocabulary are mostly consistent; add sheet still differs in density and grouping. |
| 5 | Error Prevention | 3 | Dates are constrained and owner defaults are safe; module creation/renaming remains low-feedback. |
| 6 | Recognition Rather Than Recall | 2 | Icon-only quick/data tools rely on hover help; users must infer some functions. |
| 7 | Flexibility and Efficiency | 2 | Good quick add and module filters, but no visible shortcut or batch path yet. |
| 8 | Aesthetic and Minimalist Design | 2 | Solid foundation, but card controls consume too much visual weight for a quick scanning planner. |
| 9 | Error Recovery | 2 | Trash helps deletion recovery; import/export and failed save states are not surfaced in UI. |
| 10 | Help and Documentation | 1 | Minimal contextual guidance; empty states help only a little. |
| **Total** | | **24/40** | **Acceptable foundation; needs layout and hierarchy polish before it feels effortless.** |

## Anti-Patterns Verdict

The interface does not read as generic AI marketing UI, which is good. The main weakness is product friction: task cards still look like small forms, and the default view spends too much space on repeated labels and controls instead of task scanning.

Deterministic scan returned an empty array for SwiftUI files. This scanner is primarily web/HTML oriented, so the reliable signal here is source inspection plus the current screenshot history.

## What's Working

- The left sidebar plus workspace structure is the right direction for a daily tool.
- The weekly Monday-to-Sunday model, summary band, module filters, and floating add button match the product's real workflows.
- Low-saturation note colors and the priority rail create a useful note-card language without becoming loud.

## Priority Issues

### [P1] Task cards still feel like mini forms

Why it matters: the app's core value is quick scan and quick adjustment. When every module/status/color field is boxed like a form, the eye has to parse controls before content.

Fix: keep inline menu affordances but reduce chrome, emphasize title/date/note first, and make module/owner/status/color compact aligned metadata rows.

Suggested command: `$impeccable layout native task cards`

### [P1] Default-window density is still too low

Why it matters: a planner should show several tasks at once. The current adaptive card width and summary/header proportions can limit the main workspace to too few cards.

Fix: shorten header/summary, reduce card minimum width, and tune task-card height so three cards can fit across common desktop widths.

Suggested command: `$impeccable polish native planner workspace`

### [P2] Icon-only sidebar tools are efficient but less recognizable

Why it matters: quick-view and personal-data controls are compact, but first-time users may not know which icon means current, past, done, trash, export, or import without hovering.

Fix: use short visible labels for quick-view controls where space allows, and keep personal data icon-only because those are less common actions.

Suggested command: `$impeccable clarify native sidebar controls`

### [P2] Add-task sheet uses panels but still feels heavier than the sidebar language

Why it matters: adding work should feel fast, not like filling a form. The current panels are cleaner than before but visually compete with the main app.

Fix: use compact row groups, make the primary title field dominant, and collapse secondary attributes into two tidy rows.

Suggested command: `$impeccable layout add task sheet`

## Persona Red Flags

**Alex (Power User)**: Can add a task quickly, but no visible keyboard accelerators or batch edit path. Dense repeated controls slow scanning.

**Jordan (First-Timer)**: Icon-only controls need hover help. The app is understandable overall, but data tools and quick filters could be clearer on first launch.

**Sam (Accessibility-Dependent User)**: Priority is conveyed visually by color rail; code should keep accessible labels/help. Several light gray labels need contrast checks after implementation.

## Questions to Consider

- Should the task card prioritize reading over editing, with controls appearing lighter until interacted with?
- Should quick-view controls show short text while personal-data tools remain icon-only?
- Should the add-task sheet be closer to a compact command panel than a modal form?
