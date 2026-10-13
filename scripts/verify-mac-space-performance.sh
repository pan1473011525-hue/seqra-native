#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASELINE=0
VIRTUALIZED=0
NATIVE_INPUT=0
SOURCE_REF=""
STARTUP_RUNS=""
argument_error() {
  echo "Error: $1" >&2
  echo "Usage: $0 [--baseline] [--virtualized] [--native-input] [--source-ref <git-ref>] [--startup-runs <1..20>]" >&2
  exit 2
}
while [[ $# -gt 0 ]]; do
  case "$1" in
    --baseline) BASELINE=1; shift ;;
    --virtualized) VIRTUALIZED=1; shift ;;
    --native-input) NATIVE_INPUT=1; shift ;;
    --source-ref)
      [[ $# -ge 2 && -n "${2:-}" && "${2:-}" != -* ]] || argument_error "--source-ref requires a git ref"
      [[ -z "$SOURCE_REF" ]] || argument_error "--source-ref may only be specified once"
      SOURCE_REF="$2"; shift 2 ;;
    --startup-runs)
      [[ $# -ge 2 && "${2:-}" =~ ^([1-9]|1[0-9]|20)$ ]] || argument_error "--startup-runs must be an integer from 1 to 20"
      [[ -z "$STARTUP_RUNS" ]] || argument_error "--startup-runs may only be specified once"
      STARTUP_RUNS="$2"; shift 2 ;;
    *) argument_error "unknown argument: $1" ;;
  esac
done
[[ "$NATIVE_INPUT" == 0 || -z "$STARTUP_RUNS" ]] || argument_error "--native-input cannot be combined with --startup-runs"
SOURCE_COMMIT="$(git -C "$ROOT" rev-parse --verify --end-of-options "${SOURCE_REF:-HEAD}^{commit}")"
WORK="$(mktemp -d /tmp/seqra-space-performance.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
AUDIT_BUNDLE_ID="com.seqra.audit.canvas.$(uuidgen | tr '[:upper:]' '[:lower:]')"
export SEQRA_PERF_OUTPUT="$WORK/frames"
export SEQRA_DATA_DIR="$WORK/data"
export CFFIXED_USER_HOME="$WORK/home"
mkdir -p "$SEQRA_PERF_OUTPUT" "$SEQRA_DATA_DIR" "$CFFIXED_USER_HOME"
echo "Space performance evidence: $WORK"
python3 - "$ROOT" "$WORK/source" <<'PY'
from pathlib import Path
import shutil
import sys
root, target = map(Path, sys.argv[1:])
shutil.copytree(root/'native-mac', target/'native-mac', ignore=shutil.ignore_patterns('build', '*.xcuserstate', 'xcuserdata'))
PY
cp "$ROOT/scripts/instrument-mac-space-performance.py" "$WORK/instrument-mac-space-performance.py"
if [[ -n "$SOURCE_REF" ]]; then
  git -C "$ROOT" show "$SOURCE_COMMIT:native-mac/Seqra/SpacePage.swift" > "$WORK/source/native-mac/Seqra/SpacePage.swift"
fi
python3 - "$WORK" "$SOURCE_REF" "$SOURCE_COMMIT" <<'PY'
from pathlib import Path
import hashlib
import json
import sys
work = Path(sys.argv[1])
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
metadata = {
    'source_ref': sys.argv[2] or None,
    'resolved_commit': sys.argv[3],
    'source_mode': 'git-ref' if sys.argv[2] else 'current-worktree',
    'space_page_sha256': sha(work/'source/native-mac/Seqra/SpacePage.swift'),
    'fixture_sha256': sha(work/'source/native-mac/Tests/Manual/SpaceCanvasPerformanceValidation.swift'),
    'instrument_sha256': sha(work/'instrument-mac-space-performance.py'),
}
(work/'source.json').write_text(json.dumps(metadata, indent=2) + '\n')
print('Space performance source: ' + json.dumps(metadata, sort_keys=True))
PY
RUN_ARGS=(--seqra-core-tests --seqra-space-performance-tests --seqra-space-canvas)
if [[ "$BASELINE" == 0 ]]; then RUN_ARGS+=(--expect-camera-isolation); fi
if [[ "$VIRTUALIZED" == 1 ]] || rg -q 'private final class CanvasVisibilityController' "$WORK/source/native-mac/Seqra/SpacePage.swift"; then RUN_ARGS+=(--expect-virtualized-canvas); fi
if [[ "$NATIVE_INPUT" == 1 ]]; then RUN_ARGS+=(--exercise-native-canvas-input); fi
if [[ -n "$STARTUP_RUNS" ]]; then RUN_ARGS+=(--seqra-space-startup-only); fi
python3 "$WORK/instrument-mac-space-performance.py" "$WORK/source"
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO \
  PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" build > "$WORK/build.log" 2>&1
APP="$WORK/DerivedData/Build/Products/Debug/Seqra.app"
ACTUAL_BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
[[ "$ACTUAL_BUNDLE_ID" == "$AUDIT_BUNDLE_ID" ]]
echo "Isolated bundle ID: $ACTUAL_BUNDLE_ID"
RELAY_PID=""
if [[ "$NATIVE_INPUT" == 1 ]]; then
  export SEQRA_NATIVE_EVENT_RELAY="$WORK/native-input"
  mkdir -p "$SEQRA_NATIVE_EVENT_RELAY"
  swiftc -swift-version 6 -parse-as-library "$ROOT/native-mac/Tests/Manual/NativeEventRelay.swift" -o "$WORK/native-event-relay"
  "$WORK/native-event-relay" "$SEQRA_NATIVE_EVENT_RELAY" > "$WORK/relay.log" 2>&1 &
  RELAY_PID=$!
  SEQRA_CLEANUP_RELAY_PID="$RELAY_PID"
fi
if [[ -n "$STARTUP_RUNS" ]]; then
  for ((RUN_INDEX=1; RUN_INDEX<=STARTUP_RUNS; RUN_INDEX++)); do
    RUN_WORK="$(printf '%s/run-%02d' "$WORK" "$RUN_INDEX")"
    export SEQRA_PERF_OUTPUT="$RUN_WORK/frames"
    export SEQRA_DATA_DIR="$RUN_WORK/data"
    export CFFIXED_USER_HOME="$RUN_WORK/home"
    mkdir -p "$SEQRA_PERF_OUTPUT" "$SEQRA_DATA_DIR" "$CFFIXED_USER_HOME"
    echo "Space startup run $RUN_INDEX/$STARTUP_RUNS: $RUN_WORK"
    RUN_STATUS=0
    "$APP/Contents/MacOS/Seqra" "${RUN_ARGS[@]}" > "$RUN_WORK/run.log" 2>&1 || RUN_STATUS=$?
    cat "$RUN_WORK/run.log"
    [[ "$RUN_STATUS" == 0 ]]
    rg -q '^SEQRA_SPACE_STARTUP_TESTS_PASSED$' "$RUN_WORK/run.log"
  done
  exit 0
fi
RUN_STATUS=0
if [[ "$NATIVE_INPUT" == 1 ]]; then
  open -n -W --stdout "$WORK/run.log" --stderr "$WORK/run.log" \
    --env "SEQRA_PERF_OUTPUT=$SEQRA_PERF_OUTPUT" --env "SEQRA_DATA_DIR=$SEQRA_DATA_DIR" \
    --env "CFFIXED_USER_HOME=$CFFIXED_USER_HOME" --env "SEQRA_NATIVE_EVENT_RELAY=$SEQRA_NATIVE_EVENT_RELAY" \
    "$APP" --args "${RUN_ARGS[@]}" || RUN_STATUS=$?
else
  "$APP/Contents/MacOS/Seqra" "${RUN_ARGS[@]}" > "$WORK/run.log" 2>&1 || RUN_STATUS=$?
fi
cat "$WORK/run.log"
[[ "$RUN_STATUS" == 0 ]]
rg -q '^SEQRA_SPACE_PERFORMANCE_TESTS_PASSED$' "$WORK/run.log"
