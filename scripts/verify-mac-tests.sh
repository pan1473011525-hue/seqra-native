#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-mac-tests.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
mkdir -p "$WORK/home" "$WORK/data"
echo "XCTest evidence: $WORK"
# A logic-test bundle loads production code without launching SeqraApp. Xcode
# forwards TEST_RUNNER_* variables to the test process before Foundation starts.
TEST_RUNNER_CFFIXED_USER_HOME="$WORK/home" \
TEST_RUNNER_SEQRA_DATA_DIR="$WORK/data" \
xcodebuild -project "$ROOT/native-mac/Seqra.xcodeproj" -scheme SeqraTests \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath "$WORK/DerivedData" -resultBundlePath "$WORK/SeqraTests.xcresult" \
  CODE_SIGNING_ALLOWED=NO test "$@" > "$WORK/xcodebuild.log" 2>&1 || {
    cat "$WORK/xcodebuild.log"
    exit 1
  }
sed -n '/Test Suite.*started/,$p' "$WORK/xcodebuild.log"
echo "SEQRA_XCTEST_PASSED"
