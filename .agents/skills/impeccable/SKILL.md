---
name: impeccable
description: Design, review, or refine frontend UI and UX while preserving the project's visual system. Use for interface work, not backend-only changes.
---

# Impeccable

Deliver the requested interface or review using the existing product, framework,
components, and design language. Explicit user scope and accepted direction govern
this skill and its references. A planning-only request ends with a plan; an
implementation request continues through relevant validation and fixes.

## Context and routing

Read PRODUCT.md, DESIGN.md, representative components, or tokens when they answer
questions relevant to the target. Missing context files do not block a local fix.
Use `scripts/context.mjs` only when useful; optional update notices are not a task
prerequisite. Do not install updates or generate a random palette as routine setup.

For an explicit command, load its reference below. Otherwise choose the closest
workflow from the user's intent; ask only when the distinction materially changes
the result. With no target or task, briefly explain relevant commands rather than
running a project-wide scan. Consult `reference/product.md` for substantial app UI
work or `reference/brand.md` for substantial marketing work when needed.

Reference interviews, aesthetic examples, and process checklists guide judgment;
they do not add approval gates to an already authorized task. Preserve technical
contracts, security controls, user-requested review gates, and live-mode acceptance.

## Quality boundaries

- Preserve existing identity and approved references; choose visual treatments to
  serve this interface rather than applying universal color, radius, or motif bans.
- Retain semantic controls, keyboard access, readable contrast, reduced-motion
  support, and layouts that accommodate the actual content and target viewports.
- Keep content visible if animation initialization fails. Prevent clipped popovers
  and lifecycle leaks. Use real assets where the brief depends on real imagery.
- Inspect changed visual behavior in the appropriate browser or native app. Run
  checks that cover the change; repeat or broaden them for failures or unresolved
  risks. Report limits instead of treating a clean detector result as visual proof.
- Use mock generation only when requested or when it resolves a meaningful design
  question; see `reference/codex.md`. Asset work does not require delegation.

## Commands

| Command | Category | Description | Reference |
|---|---|---|---|
| `craft [feature]` | Build | Shape, then build a feature end-to-end | [reference/craft.md](reference/craft.md) |
| `shape [feature]` | Build | Plan UX/UI before writing code | [reference/shape.md](reference/shape.md) |
| `init` | Build | Set up project context: PRODUCT.md, DESIGN.md, live config, next steps | [reference/init.md](reference/init.md) |
| `document` | Build | Generate DESIGN.md from existing project code | [reference/document.md](reference/document.md) |
| `extract [target]` | Build | Pull reusable tokens and components into design system | [reference/extract.md](reference/extract.md) |
| `critique [target]` | Evaluate | UX design review with heuristic scoring | [reference/critique.md](reference/critique.md) |
| `audit [target]` | Evaluate | Technical quality checks (a11y, perf, responsive) | [reference/audit.md](reference/audit.md) |
| `polish [target]` | Refine | Final quality pass before shipping | [reference/polish.md](reference/polish.md) |
| `bolder [target]` | Refine | Amplify safe or bland designs | [reference/bolder.md](reference/bolder.md) |
| `quieter [target]` | Refine | Tone down aggressive or overstimulating designs | [reference/quieter.md](reference/quieter.md) |
| `distill [target]` | Refine | Strip to essence, remove complexity | [reference/distill.md](reference/distill.md) |
| `harden [target]` | Refine | Production-ready: errors, i18n, edge cases | [reference/harden.md](reference/harden.md) |
| `onboard [target]` | Refine | Design first-run flows, empty states, activation | [reference/onboard.md](reference/onboard.md) |
| `animate [target]` | Enhance | Add purposeful animations and motion | [reference/animate.md](reference/animate.md) |
| `colorize [target]` | Enhance | Add strategic color to monochromatic UIs | [reference/colorize.md](reference/colorize.md) |
| `typeset [target]` | Enhance | Improve typography hierarchy and fonts | [reference/typeset.md](reference/typeset.md) |
| `layout [target]` | Enhance | Fix spacing, rhythm, and visual hierarchy | [reference/layout.md](reference/layout.md) |
| `delight [target]` | Enhance | Add personality and memorable touches | [reference/delight.md](reference/delight.md) |
| `overdrive [target]` | Enhance | Push past conventional limits | [reference/overdrive.md](reference/overdrive.md) |
| `clarify [target]` | Fix | Improve UX copy, labels, and error messages | [reference/clarify.md](reference/clarify.md) |
| `adapt [target]` | Fix | Adapt for different devices and screen sizes | [reference/adapt.md](reference/adapt.md) |
| `optimize [target]` | Fix | Diagnose and fix UI performance | [reference/optimize.md](reference/optimize.md) |
| `live` | Iterate | Visual variant mode: pick elements in the browser, generate alternatives | [reference/live.md](reference/live.md) |

`teach` aliases `init`. `pin` / `unpin` use
`node .agents/skills/impeccable/scripts/pin.mjs <pin|unpin> <command>` only when
requested; the script writes shortcuts to the project's harness directories.
For `hooks`, read [reference/hooks.md](reference/hooks.md). Live mode uses
[reference/live.md](reference/live.md); preserve its source-write, event, and CSP
contracts. These management features are not setup steps for ordinary UI edits.
