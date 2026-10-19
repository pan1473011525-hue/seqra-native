#!/usr/bin/env bash
# Builds an isolated copy of the production Today renderer. No audit hook enters
# the normal app target; all injection is confined to the disposable source copy.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-today-overdue.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
AUDIT_BUNDLE_ID="com.seqra.audit.overdue.$(basename "$WORK" | tr '[:upper:]' '[:lower:]')"
mkdir -p "$WORK/source" "$WORK/home" "$WORK/data" "$WORK/evidence"
echo "Today overdue UI evidence: $WORK"
echo "This opens only the isolated audit app. Do not run another GUI audit concurrently."
rsync -a --exclude build --exclude xcuserdata "$ROOT/native-mac/" "$WORK/source/native-mac/"
FIXTURE="$ROOT/native-mac/Tests/Manual/TodayOverdueAudit.swift"
shasum -a 256 "$FIXTURE" "$WORK/source/native-mac/Seqra/TodayPage.swift" \
  "$WORK/source/native-mac/Seqra/GlassWorkspace.swift" > "$WORK/source-sha256.txt"
python3 - "$WORK/source/native-mac/Seqra" "$FIXTURE" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
def once(source, old, new):
    if source.count(old) != 1:
        raise SystemExit('Overdue audit injection no longer matches: ' + old)
    return source.replace(old, new, 1)
p = root / 'CoreReliabilityTests.swift'
s = p.read_text()
s = once(s, '        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }', '''        if ProcessInfo.processInfo.arguments.contains("--seqra-today-overdue-audit") {
            do { try await TodayOverdueAudit.run(); print("SEQRA_TODAY_OVERDUE_AUDIT_PASSED"); fflush(stdout); exit(0) }
            catch { print("SEQRA_TODAY_OVERDUE_AUDIT_FAILED: \\(error)"); fflush(stdout); exit(1) }
        }
        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }''')
end = s.rfind('#endif')
if end == -1: raise SystemExit('Core DEBUG boundary missing')
p.write_text(s[:end] + Path(sys.argv[2]).read_text() + '\n' + s[end:])
p = root / 'TodayPage.swift'
s = p.read_text()
s = once(s, '        .seqraPlainScroll()', '''        .seqraPlainScroll()
        .background(TodayOverdueAuditProjectionProbe(projection: .init(
            day: appState.todayDate,
            focus: focusTasks.map(\\.id), upcoming: activeTodayTasks.map(\\.id),
            overdue: overdueTasks.map(\\.id), completed: completedTodayTasks.map(\\.id))))
        .onReceive(NotificationCenter.default.publisher(for: TodayOverdueAudit.toggleNotification)) { event in
            if let id = event.userInfo?["id"] as? UUID, let task = store.tasks.first(where: { $0.id == id }) {
                toggleCompletion(task)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: TodayOverdueAudit.expandNotification)) { event in
            showsCompleted = event.userInfo?["expanded"] as? Bool ?? true
        }''')
s = once(s, '            .taskPresentationSource(task.id)',
    '            .taskPresentationSource(task.id)\n            .background(TodayOverdueAuditSourceProbe(id: task.id))')
p.write_text(s)
PY
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" \
  build > "$WORK/build.log" 2>&1 || { tail -n 100 "$WORK/build.log"; exit 1; }
APP="$WORK/DerivedData/Build/Products/Debug/Seqra.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist")" == "$AUDIT_BUNDLE_ID" ]]
RESULT=0
for MODE in exercise restart; do
  if ! open -n -W "$APP" --env "CFFIXED_USER_HOME=$WORK/home" --env "SEQRA_DATA_DIR=$WORK/data" \
    --env "SEQRA_OVERDUE_OUTPUT=$WORK/evidence" --stdout "$WORK/$MODE.log" --stderr "$WORK/$MODE-errors.log" \
    --args --seqra-core-tests --seqra-today-overdue-audit "--seqra-overdue-mode=$MODE"; then RESULT=1; fi
  cat "$WORK/$MODE.log"
  if ! rg -q '^SEQRA_TODAY_OVERDUE_AUDIT_PASSED$' "$WORK/$MODE.log"; then
    cat "$WORK/$MODE-errors.log"
    RESULT=1
    break
  fi
done
# Unique bundle preferences only. The cleanup trap unregisters the test app and
# removes the exact generated build subdirectories even after a test failure.
defaults delete "$AUDIT_BUNDLE_ID" >/dev/null 2>&1 || true
if [[ "$RESULT" == 0 ]]; then echo "SEQRA_TODAY_OVERDUE_UI_VERIFIED"; fi
exit "$RESULT"
