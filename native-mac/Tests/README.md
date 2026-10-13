# Native macOS tests

Run `npm run verify:mac-tests` (or `bash scripts/verify-mac-tests.sh`). Requires Xcode with macOS 14+ SDK and command-line tools selected. The script creates a disposable home/data directory, builds the shared `SeqraTests` scheme, runs XCTest, and retains its console log and `.xcresult` under the printed `/tmp/seqra-mac-tests.*` path. No app, delivered package, user database, server, or login item is launched/modified.

`SeqraTests` is an **unhosted XCTest bundle**: its Sources reference the production files themselves, including the app's declarations, but XCTest loads the bundle without invoking `SeqraApp.main`. There is no copied implementation and no `TEST_HOST`. Swift 6 remains enabled. `CFFIXED_USER_HOME` isolates Foundation filesystem paths, but macOS cfprefsd can still write account preferences. This unhosted runner does not use the product preference domain; `TestWorkspace` rejects both product bundle IDs. `SEQRA_DATA_DIR` and explicit per-test database URLs isolate SQLite storage. Native application fixtures below build a unique audit bundle ID and verify it before launch; do not launch the product-ID Debug app assuming CFFIXED alone isolates preferences. Tests run serially because the old mutation queue uses `UserDefaults.standard`.

## Former standalone validations

| Former executable | Executable replacement |
| --- | --- |
| CycleCalculatorBoundaryValidation | `testCycleBoundaries`: actual natural week/month/quarter start/end dates |
| DailyFocusRepositoryValidation | `testRepositoryBehavior`: SQLite add/remove/reorder, date separation, queued sync intent |
| TaskFolderLinkRepositoryValidation | `testRepositoryBehavior`: SQLite folder bind/rebind/missing directory/payload isolation/update preservation/remove |
| MacUIDataBoundaryValidation | `testTaskEncodingExcludesDeviceLocalFolderMetadata`, `testRemoteDailyFocusMergeUsesDateAndTaskIdentity`, `testAllBuiltInThemesProduceValidPalettes`; folder/date behavior also covered by the preceding two suites |

The former source-string assertions about visual composition have been moved to the explicit manual checklist below with user approval. They are **not automatically verified** and removing a text match does not imply that its visual expectation changed. Production visuals are unchanged by the test migration. LAN transport and accessibility interactions need the separate behavioral/interactive checks described below; source spelling was never proof of them.

## Preserved manual and integration checklist

Use an isolated Debug fixture (`--seqra-glass-qa`) and record pass/fail, app build, and screenshots/interaction evidence for each row. Until such evidence is recorded, every row is **unverified**.

- Data sharing: sync an updated task while a local folder is linked; verify the local mapping survives, and no folder path/bookmark, canvas image path, backup or UI preference appears in the outbound workspace payload.
- Daily Focus LAN: add, reorder, remove and receive focus placements over LAN; the task must remain independently assignable on two dates, and replay must deduplicate by date + task identity.
- Sidebar: primary routes are Today → Cycle → Task → Data; Space is separate. VoiceOver exposes primary-route and Space execution-task counts; Settings and Trash have no count badge.
- Task detail: actions remain folder → focus → close. VoiceOver labels distinguish folder bound/unbound and focus selected/unselected; close says “关闭任务详情”.
- Motion: macOS Reduce Motion reduces the app's animation rather than merely changing a stored preference.
- Space canvas geometry: unscaled column width 240, column gap 16, root width 300, connector height 48; zoom range 0.5–1.6. The canvas has no glass/ultra-thin material.
- Space list: no intermediate white card behind the list. Canvas mode switch retains its original segmented appearance.
- Cycle: both filters use the shared segmented-control appearance and behavior.
- Task grouping: workflow remains todo → planning → active; a nonempty overdue group appears first, and an empty overdue group follows the workflow.
- Today: inheritance uses the `calendar-sync` Lucide icon and its resource renders correctly.
- Data page: content width comes from the stable outer viewport, remains independent of report/scroll state, and the scroll-content canvas keeps the viewport width.
- Settings controls: custom shared toggle style, custom stepper and action-button style; no mixed system switches or system steppers. Close action uses the shared segmented control, not a menu picker.
- Backup row: retention count → data directory → backup directory → backup now, in that order.
- Server-connection row: start service, stop service and refresh service remain together. Sync-security row keeps the shield and “立即同步” together.
- Themes: all six built-in themes remain selectable and usable: seqraPurple, nightBlue, ricePaper, inkGreen, sakuraPink, graphite. The automated check covers enumeration/valid color data, not rendered appearance.

Run `bash scripts/verify-mac-sync-restart.sh` for the additional cross-process pending-edit regression. It builds once, then runs separate writer/reader XCTest processes against a newly created disposable home/database. Run all native window/Core/menu experiments serially; competing windows can change focus and invalidate keyboard evidence.

## Reproducible native application and performance checks

Run these serially on a macOS graphical session. They compile temporary copies of the actual application with its real icon resources and a unique `com.seqra.audit.*` bundle ID. Temporary source instrumentation is never added to the shipping target. `CFFIXED_USER_HOME`/`SEQRA_DATA_DIR` isolate files; unique bundle and suite IDs isolate preferences from the product domains. Audit preferences may be written under the account Library/Preferences by cfprefsd.

Each runner unregisters its temporary macOS apps and removes build products/caches on exit, including failure. Console logs, screenshots, JSON, source snapshots, `.xcresult` and DerivedData/Logs remain at the printed evidence path. A cleanup failure stays visible and does not turn a failed test into success. See `docs/seqra-development-rules.md` section 8 for the artifact policy.

- `npm run verify:mac-space-performance`: fixed 600-task scene; asserts camera isolation, virtualized mounting, layout invalidation and canvas/list geometry. Before/after timings and limitations are in `AuditContinuationReport.md`.
- `npm run verify:mac-frame-capture`: native click/open/close and source/fallback geometry. Add `-- --baseline e93292c` to compare the previous production implementation with the same fixture.
- `bash scripts/verify-mac-card-flip.sh`: real small canvas cards at 100%/50%, a 44-point task row, a large focus card and missing-source fallback. Add `--baseline 3222545` to reproduce the old geometry failures with the same fixture, or `--reduced` to check reduced motion. See `SmallCardFlipReport.md`; screenshots are taken only before/after animation so capture does not stall its main-thread samples.
- `npm run verify:mac-summary-persistence`: actual SwiftUI lifecycle, native text focus, Escape, save-failure cancellation, successful quit, second-process reload.
- `npm run verify:mac-ui-smoke`: requires the invoking terminal/Codex to have Accessibility and Screen Recording permission; only the unique audit app is controlled. Routes, six themes, screenshots and isolated native JSON file panels.

The continuation report records which runtime and visual checks actually passed. A test failing because permissions or native focus were unavailable remains a failure; do not label it verified or remove assertions to make it green. For real canvas input use `bash scripts/verify-mac-space-performance.sh --native-input`; it refuses to send system input when the audit app cannot become frontmost (including a locked session). The 2026-10-13 unlocked run passed native wheel/middle-button/minimap input, ordinary and offscreen drag/drop with SQLite verification, scroller reveal/fade, and PageDown/PageUp with the actual document responder retained. Bare End did not scroll in either eager or lazy comparison; Home and keyboard reachability of the final row remain unverified. See `AuditContinuationReport.md` for actual output and retained failed diagnostics. Native automation is not a claim of human VoiceOver or phone testing.


For repeated initial-layout measurements, run `bash scripts/verify-mac-space-performance.sh --source-ref ca79e2b --startup-runs 5`, then the same command without `--source-ref`. The ref selects only SpacePage from that commit; the current fixture and instrumentation are identical on both sides and their hashes are recorded in `source.json`. Each run is a new process with its own temporary files. Startup-only runs do not replace the full native-input regression. See `E4StartupFollowup.md` for timing definitions, the same 600-task dataset, and observed benefits/costs.
