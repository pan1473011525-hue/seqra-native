#!/usr/bin/env bash
set -euo pipefail
SOURCE="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-mac-tests.XXXXXX)"
source "$SOURCE/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
mkdir -p "$WORK/home" "$WORK/data"
echo "Cross-process XCTest evidence: $WORK"
xcodebuild -project "$SOURCE/native-mac/Seqra.xcodeproj" -scheme SeqraTests \
  -configuration Debug -destination 'platform=macOS' -derivedDataPath "$WORK/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build-for-testing > "$WORK/build.log" 2>&1 || { tail -100 "$WORK/build.log"; exit 1; }
XCTESTRUN="$(rg --files --hidden --no-ignore "$WORK/DerivedData/Build/Products" -g '*.xctestrun' | head -1)"
if [[ -z "$XCTESTRUN" ]]; then echo "Missing generated xctestrun manifest"; exit 1; fi
echo "Generated xctestrun: $XCTESTRUN"
for PHASE in write read; do
  TEST_RUNNER_CFFIXED_USER_HOME="$WORK/home" \
  TEST_RUNNER_SEQRA_DATA_DIR="$WORK/data" \
  TEST_RUNNER_SEQRA_SYNC_RESTART_PHASE="$PHASE" \
  xcodebuild -xctestrun "$XCTESTRUN" -destination 'platform=macOS' \
    -resultBundlePath "$WORK/$PHASE.xcresult" \
    test-without-building \
    -only-testing:SeqraTests/SyncInFlightEditTests/testSpaceAndModuleRenameDuringPushSurvivePullAndRestart \
    > "$WORK/$PHASE.log" 2>&1 || { cat "$WORK/$PHASE.log"; exit 1; }
  rg 'PASS restart|Executed 1 test|TEST EXECUTE SUCCEEDED' "$WORK/$PHASE.log"
done
