#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-space-performance.XXXXXX)"
AUDIT_BUNDLE_ID="com.seqra.audit.canvas.$(uuidgen | tr '[:upper:]' '[:lower:]')"
export SEQRA_PERF_OUTPUT="$WORK/frames"
export SEQRA_DATA_DIR="$WORK/data"
export CFFIXED_USER_HOME="$WORK/home"
mkdir -p "$SEQRA_PERF_OUTPUT" "$SEQRA_DATA_DIR" "$CFFIXED_USER_HOME"
echo "Space performance evidence: $WORK"
EXPECTATION_ARGS=(--expect-camera-isolation)
if [[ "${1:-}" == "--baseline" ]]; then EXPECTATION_ARGS=(); fi
if [[ "${1:-}" == "--virtualized" ]]; then EXPECTATION_ARGS+=(--expect-virtualized-canvas); fi
python3 - "$ROOT" "$WORK/source" <<'PY'
from pathlib import Path
import shutil
import sys
root, target = map(Path, sys.argv[1:])
shutil.copytree(root/'native-mac', target/'native-mac', ignore=shutil.ignore_patterns('build', '*.xcuserstate', 'xcuserdata'))
PY
python3 "$ROOT/scripts/instrument-mac-space-performance.py" "$WORK/source"
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO \
  PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" build > "$WORK/build.log" 2>&1
APP="$WORK/DerivedData/Build/Products/Debug/Seqra.app"
ACTUAL_BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
[[ "$ACTUAL_BUNDLE_ID" == "$AUDIT_BUNDLE_ID" ]]
echo "Isolated bundle ID: $ACTUAL_BUNDLE_ID"
if "$APP/Contents/MacOS/Seqra" --seqra-core-tests --seqra-space-performance-tests --seqra-space-canvas "${EXPECTATION_ARGS[@]}" > "$WORK/run.log" 2>&1; then
  cat "$WORK/run.log"
else
  cat "$WORK/run.log"
  exit 1
fi
rg -q '^SEQRA_SPACE_PERFORMANCE_TESTS_PASSED$' "$WORK/run.log"
