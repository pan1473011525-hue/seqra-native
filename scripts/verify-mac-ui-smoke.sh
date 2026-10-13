#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-ui-smoke.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/build/Build" "$WORK/build/ModuleCache.noindex" \
  "$WORK/build/Index.noindex" "$WORK/build/SDKStatCaches.noindex" \
  "$WORK/build/SDKExplicitPrecompiledModules" "$WORK/build/CompilationCache.noindex"
echo "Native UI smoke evidence: $WORK"
mkdir -p "$WORK/source" "$WORK/home" "$WORK/data"
rsync -a --exclude build "$ROOT/native-mac/" "$WORK/source/native-mac/"
python3 - "$WORK/source/native-mac" "$ROOT/native-mac/Tests/Manual/NativeUISmoke.swift" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
app = root / 'Seqra/SeqraApp.swift'
s = app.read_text()
needle = 'HistoryMenuController.shared.install(store: store)'
assert s.count(needle) == 1
s = s.replace(needle, needle + '\n                    await NativeUISmoke.run(store: store, state: appState)')
app.write_text(s)
settings = root / 'Seqra/SettingsView.swift'
s = settings.read_text()
for kind in ['NSSavePanel', 'NSOpenPanel']:
    needle = f'        let panel = {kind}()'
    assert s.count(needle) == 1
    s = s.replace(needle, needle + '\n        NativeUISmoke.prepare(panel: panel)')
settings.write_text(s)
with (root / 'Seqra/CoreReliabilityTests.swift').open('a') as f:
    f.write('\n#if DEBUG\n' + Path(sys.argv[2]).read_text() + '\n#endif\n')
PY
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug -derivedDataPath "$WORK/build" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="com.seqra.audit.ui.${WORK##*.}" build > "$WORK/build.log" 2>&1
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$WORK/build/Build/Products/Debug/Seqra.app/Contents/Info.plist")" == "com.seqra.audit.ui.${WORK##*.}" ]]
swiftc "$ROOT/native-mac/Tests/Manual/AuditAX.swift" -o "$WORK/audit-ax"
python3 "$ROOT/scripts/run-mac-ui-smoke.py" "$WORK" "$WORK/build/Build/Products/Debug/Seqra.app"
cat "$WORK/smoke.log"
rg -q '^SEQRA_NATIVE_UI_SMOKE_PASSED$' "$WORK/smoke.log"
