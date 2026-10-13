#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-summary-gui.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
QA_BUNDLE_ID="com.seqra.audit.summary.$(uuidgen | tr '[:upper:]' '[:lower:]')"
mkdir -p "$WORK/home" "$WORK/data" "$WORK/source/native-mac"
echo "Summary application evidence: $WORK"
rsync -a --exclude build "$ROOT/native-mac/" "$WORK/source/native-mac/"
# The fixture only instruments this disposable app, never the checkout/product.
python3 - "$WORK/source/native-mac" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1])
p=root/'Seqra/WorkSummaryViews.swift';s=p.read_text()
anchor='static let shared = SummaryHistory()'
assert s.count(anchor)==1
p.write_text(s.replace(anchor,'static let shared = SummaryHistory(defaults: SummaryPersistenceAppQA.defaults, write: SummaryPersistenceAppQA.persist)'))
p=root/'Seqra/SeqraApp.swift';s=p.read_text()
anchor='''                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--seqra-menu-tests") {'''
assert s.count(anchor)==1
p.write_text(s.replace(anchor,'''                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--seqra-summary-persistence-qa") {
                        await SummaryPersistenceAppQA.run(store: store)
                        return
                    }
                    if ProcessInfo.processInfo.arguments.contains("--seqra-menu-tests") {''',1))
p=root/'Seqra/CoreReliabilityTests.swift';p.write_text(p.read_text()+'\n'+(root/'Tests/SummaryPersistenceAppFixture.swift').read_text())
PY
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra \
  -configuration Debug -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$QA_BUNDLE_ID" build > "$WORK/build.log" 2>&1 || { cat "$WORK/build.log"; exit 1; }
APP_BUNDLE="$WORK/DerivedData/Build/Products/Debug/Seqra.app"
ACTUAL_BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_BUNDLE/Contents/Info.plist")"
[[ "$ACTUAL_BUNDLE_ID" == "$QA_BUNDLE_ID" ]] || { echo "Refusing unexpected app bundle ID" >&2; exit 1; }
echo "Isolated bundle ID: $ACTUAL_BUNDLE_ID"
APP="$APP_BUNDLE/Contents/MacOS/Seqra"
# LaunchServices is required for the actual SwiftUI Scene lifecycle. Preferences
# are isolated by unique bundle/suite IDs: cfprefsd may ignore CFFIXED_USER_HOME.
# The independent second app reads the first app's actual termination commit.
for phase in write read; do
  : > "$WORK/$phase.log"
  : > "$WORK/$phase.stderr.log"
  open -n -W "$APP_BUNDLE" \
    --env "CFFIXED_USER_HOME=$WORK/home" --env "SEQRA_DATA_DIR=$WORK/data" \
    --env "SEQRA_SUMMARY_QA_PHASE=$phase" --env "SEQRA_SUMMARY_QA_SUITE=$QA_BUNDLE_ID.history" \
    --env "SEQRA_SUMMARY_QA_ACCOUNT_HOME=$HOME" \
    --stdout "$WORK/$phase.log" --stderr "$WORK/$phase.stderr.log" \
    --args --seqra-glass-qa --seqra-demo-data --seqra-summary-persistence-qa &
  app_pid=$!
  # Bounded wait prevents a fixture failure from leaving an app indefinitely open.
  for attempt in {1..300}; do
    if ! kill -0 "$app_pid" 2>/dev/null; then break; fi
    sleep 0.1
  done
  if kill -0 "$app_pid" 2>/dev/null; then
    kill "$app_pid"
    pkill -f "$APP_BUNDLE/Contents/MacOS/Seqra" || true
    echo "Summary app phase $phase timed out; see $WORK/$phase.log" >&2
    exit 1
  fi
  wait "$app_pid" || { cat "$WORK/$phase.log"; exit 1; }
  cat "$WORK/$phase.log"
  cat "$WORK/$phase.stderr.log"
  if [[ "$phase" == write ]]; then rg -q 'E8_APP_WRITE_PASSED' "$WORK/$phase.log"; else rg -q 'E8_APP_READ_PASSED' "$WORK/$phase.log"; fi
done
echo "SEQRA_SUMMARY_APPLICATION_TESTS_PASSED"
