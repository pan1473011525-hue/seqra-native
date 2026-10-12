# Audit evidence index

Durable local evidence directory:

`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence`

Copy result: `EVIDENCE_ARCHIVED files=630 bytes=10274129`. Copies were byte/SHA256 checked against the original `/tmp/seqra-native-audit-p1` evidence. This is a local archive, not an off-device backup.

Manifest: `SHA256-index.json`

SHA256: `68327f2d068a68787deaea6bc3eb10adadc3913c912a390245ba00bab4243788`

Verify the manifest with `shasum -a 256 '/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence/SHA256-index.json'`. Each entry records its relative path, byte count and SHA256 for independent verification.

| Result | Evidence relative to archive |
| --- | --- |
| A–D final 47 XCTest / 0 failures | `P1-final-xctest-overlay.log`, `p1-followup.xcresult/` |
| Debt final 57 XCTest / 0 failures | `final-xctest-overlay.log`, `final-debt.xcresult/` |
| Both branches Core/menu pass | `P1-final-core-overlay.log`, `final-core-overlay.log`; underlying logs in `core-runs/` |
| Final Debug build and packaged sync | `final-build-overlay.log`, `final-packaged-overlay.log`, `final-lifecycle-overlay.log` |
| Server behavior and protocol | `final-server-security.log`, `final-server-transport.log`, `final-server-sync.log`, `G1/ios-contract.log` |
| Original test-entry mutation experiment | `A1-clean-green.log`, `A1-mutation-red.log`, `A1-restored-green.log` |
| In-flight edit failure and fix | `B-sync-followup/EVIDENCE.md`, `baseline-tests.log`, `patched-tests.log`, `ad-patched-tests.log` within that directory |
| Cross-process persistence | `final-sync-restart.log`; reproduce with checked-in `scripts/verify-mac-sync-restart.sh` |
| Custom-scroller negative and positive experiment | `scroll-overlay-before.log`, `final-xctest-overlay.log`; original metrics 360×320→343×303, fixed unchanged |
| Performance before/after and limitations | `E1/`, `E2/`, `SpacePerf/`, `E5/`, `E6/`, `E7/`, `E8/`, `E9/` |
| Dead-code reference checks and preservation proofs | `F-small/`, `F-context/`, `F-free-canvas/`, `F-theme/`, `F-cycle-calendar/`, `F-today-weekly/` |
| Native trash keyboard experiment | `G5/report.md`, `G5/final-experiment.log`, `G5/experiment-only.patch`, `G5/reproduce.sh` |
| Accessibility scope and initial failed AX attempt | `G4/report.md` |
| Actual isolated Settings screenshot | `ui-smoke/settings-window.png`; captured before final overlay fix; JSON pane not inspected |
| Version mutations and manifest guards | `G1/EVIDENCE.md`, `G1/version-tools.log` |
| Final protected paths and archive checks | `final-boundaries.log`, `verify-final-boundaries.py` |

Reports refer to original `/tmp` paths because those were the actual execution locations. Their relative log/report/patch names are preserved here. DerivedData and temporary source checkouts are not copied; reproduce from the recorded Git baseline plus the recorded patch where needed. Experiment-only G5 and E5 code is not production code. Positive results do not erase retained failed attempts or expand manual/device coverage.

User-approved product-file archive is separate, at the parent archive directory: `RepositoryArchive-ai-tooling.json`, `RepositoryArchive-large-previews.json`, and `RepositoryArchive-legacy-widget.json` in this test directory index 126 files / 75,710,670 bytes. `docs/verification/` and Git history were not rewritten.


## E3/E4/E5/E8 continuation — 2026-10-13

Durable evidence: `/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-p2`. 168 curated files / 16862407 bytes; every copy SHA256-matched its source. `SHA256MANIFEST.json` SHA256: `7b32a50461183de01b143ca1afd9da001613b68c94663cc9ddc742a3b5d8871d`. Includes fixed-fixture before/after logs, geometry frames, E8 real-process saves, original failing runs, lock-screen rejection, Core focus diagnostic and isolated UI screenshots. Excludes DerivedData, app binaries, real preference contents and the earlier file-panel AX dump containing unrelated Documents filenames.

Current outcome/limitations and exact commands: `AuditContinuationReport.md`. Production fixes are committed separately; the Core/menu and genuine mouse/drag/AX checks must be rerun in an unlocked session. The archive is an immutable evidence snapshot, not a shipped app.

Supplement `final-entry/`: 4 files / 92638 bytes, manifest SHA256 `11f499ca6904f2a236b6fcc4e53631be98d5fe7cb27b40a73946db3d2b1ac56d`. Final integrated space entry passes; original manifest remains unchanged.
