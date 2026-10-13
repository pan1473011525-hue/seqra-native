#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-mac-core.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
echo "Verification logs: $WORK"
mkdir -p "$WORK/home" "$WORK/data"
export CFFIXED_USER_HOME="$WORK/home" SEQRA_DATA_DIR="$WORK/data"
# cfprefsd keys preferences by bundle ID even when Foundation uses a temporary home.
AUDIT_BUNDLE_ID="com.seqra.audit.core.${WORK##*.}"
xcodebuild -project "$ROOT/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" build > "$WORK/build.log" 2>&1
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$WORK/DerivedData/Build/Products/Debug/Seqra.app/Contents/Info.plist")" == "$AUDIT_BUNDLE_ID" ]]
if ! "$WORK/DerivedData/Build/Products/Debug/Seqra.app/Contents/MacOS/Seqra" --seqra-core-tests > "$WORK/tests.log" 2>&1; then
  cat "$WORK/tests.log"
  exit 1
fi
cat "$WORK/tests.log"
rg -q '^SEQRA_MAC_CORE_TESTS_PASSED$' "$WORK/tests.log"

# Exercise the actual scene menu and keyboard event queue against an isolated DB.
open -n -W "$WORK/DerivedData/Build/Products/Debug/Seqra.app" \
  --env CFFIXED_USER_HOME="$WORK/home" --env SEQRA_DATA_DIR="$WORK/data" \
  --stdout "$WORK/menu-tests.log" --stderr "$WORK/menu-tests-errors.log" --args --seqra-menu-tests
cat "$WORK/menu-tests.log"
rg -q '^SEQRA_MENU_UNDO_TESTS_PASSED$' "$WORK/menu-tests.log"
