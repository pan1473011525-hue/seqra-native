#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-mac-core.XXXXXX)"
echo "Verification logs: $WORK"
xcodebuild -project "$ROOT/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO build > "$WORK/build.log" 2>&1
"$WORK/DerivedData/Build/Products/Debug/Seqra.app/Contents/MacOS/Seqra" --seqra-core-tests > "$WORK/tests.log" 2>&1
cat "$WORK/tests.log"
rg -q '^SEQRA_MAC_CORE_TESTS_PASSED$' "$WORK/tests.log"

# Exercise the actual scene menu and keyboard event queue against an isolated DB.
open -n -W "$WORK/DerivedData/Build/Products/Debug/Seqra.app" \
  --stdout "$WORK/menu-tests.log" --stderr "$WORK/menu-tests-errors.log" --args --seqra-menu-tests
cat "$WORK/menu-tests.log"
rg -q '^SEQRA_MENU_UNDO_TESTS_PASSED$' "$WORK/menu-tests.log"
