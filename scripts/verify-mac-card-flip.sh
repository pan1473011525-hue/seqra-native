#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASELINE=""
REDUCED=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --baseline)
      [[ $# -ge 2 ]] || { echo "Missing --baseline ref" >&2; exit 2; }
      BASELINE="$2"; shift 2 ;;
    --reduced) REDUCED=1; shift ;;
    *) echo "Usage: $0 [--baseline <git-ref>] [--reduced]" >&2; exit 2 ;;
  esac
done
WORK="$(mktemp -d /tmp/seqra-card-flip.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
AUDIT_BUNDLE_ID="com.seqra.audit.flip.$(basename "$WORK" | tr '[:upper:]' '[:lower:]')"
mkdir -p "$WORK/source" "$WORK/home" "$WORK/data"
echo "Card flip evidence: $WORK"
echo "Run without other GUI tests. This opens only the isolated audit app."
if [[ -n "$BASELINE" ]]; then
  git -C "$ROOT" archive "$BASELINE" native-mac | tar -x -C "$WORK/source"
else
  rsync -a --exclude build --exclude xcuserdata "$ROOT/native-mac/" "$WORK/source/native-mac/"
fi
FIXTURE="$ROOT/native-mac/Tests/Manual/CardFlipAudit.swift"
shasum -a 256 "$FIXTURE" "$WORK/source/native-mac/Seqra/GlassWorkspace.swift" > "$WORK/source-sha256.txt"
python3 - "$WORK/source" "$FIXTURE" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1]) / 'native-mac/Seqra'
def once(text, old, new):
    if text.count(old) != 1:
        raise SystemExit('Flip audit observer no longer matches: ' + old)
    return text.replace(old, new, 1)
p = root / 'GlassWorkspace.swift'
s = p.read_text()
lines = s.splitlines(keepends=True)
sources = [i for i, line in enumerate(lines) if 'anchorPreference(key: TaskSourceAnchors.self, value: .bounds)' in line]
if len(sources) != 1:
    raise SystemExit('Expected exactly one production source-anchor modifier')
lines.insert(sources[0] + 1, '            .background(CardFlipSourceProbe(id: id))\n')
s = ''.join(lines)
s = once(s, '.background(FlipAngleProbe(angle: angle, front: front))',
    '.background(FlipAngleProbe(angle: angle, front: front))\n            .background(CardFlipFaceProbe(angle: angle, front: front))\n            .background(CardFlipLayoutProbe(angle: angle, front: front))')
s = once(s, '.background(CardFocusRestoration())',
    '.background(CardFocusRestoration())\n                    .background(CardFlipContainerProbe())')
lines = s.splitlines(keepends=True)
captures = [i for i, line in enumerate(lines) if 'source = anchors[id]' in line]
if len(captures) != 1:
    raise SystemExit('Expected exactly one source-anchor capture observer point')
i = captures[0]
indent = lines[i][:len(lines[i]) - len(lines[i].lstrip())]
lines.insert(i + 1, indent + 'CardFlipAuditTrace.captured(source)\n')
p.write_text(''.join(lines))
p = root / 'CoreReliabilityTests.swift'
s = p.read_text()
s = once(s, '        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }',
'''        if ProcessInfo.processInfo.arguments.contains("--seqra-card-flip-audit") {
            do { try await CardFlipAudit.run(); print("SEQRA_CARD_FLIP_AUDIT_PASSED"); exit(0) }
            catch { print("SEQRA_CARD_FLIP_AUDIT_FAILED: \\(error)"); exit(1) }
        }
        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }''')
end = s.rfind('#endif')
if end == -1:
    raise SystemExit('Core DEBUG boundary missing')
p.write_text(s[:end] + Path(sys.argv[2]).read_text() + '\n' + s[end:])
PY
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" \
  build > "$WORK/build.log" 2>&1 || { tail -n 100 "$WORK/build.log"; exit 1; }
APP="$WORK/DerivedData/Build/Products/Debug/Seqra.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist")" == "$AUDIT_BUNDLE_ID" ]]
RESULT=0
for ZOOM in 100 50; do
  mkdir -p "$WORK/run-$ZOOM" "$WORK/data-$ZOOM"
  ARGS=(--seqra-core-tests --seqra-card-flip-audit "--seqra-space-zoom=$ZOOM")
  if [[ "$REDUCED" == 1 ]]; then ARGS+=(--seqra-flip-reduced); fi
  # LaunchServices creates the actual application lifecycle; direct background exec
  # can lack a key window. Each process uses the same deterministic fixture data.
  if ! open -n -W "$APP" --env "CFFIXED_USER_HOME=$WORK/home" --env "SEQRA_DATA_DIR=$WORK/data-$ZOOM" \
    --env "SEQRA_FLIP_OUTPUT=$WORK/run-$ZOOM" --stdout "$WORK/run-$ZOOM/tests.log" \
    --stderr "$WORK/run-$ZOOM/errors.log" --args "${ARGS[@]}"; then RESULT=1; fi
  cat "$WORK/run-$ZOOM/tests.log"
  if ! rg -q '^SEQRA_CARD_FLIP_AUDIT_PASSED$' "$WORK/run-$ZOOM/tests.log"; then RESULT=1; fi
done
python3 - "$WORK" <<'PY'
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
hashes = [re.findall(r'CARD_FLIP_FIXTURE tasks=5 canvasTasks=2 sha256=([0-9a-f]{64})', (root / f'run-{zoom}/tests.log').read_text()) for zoom in [100, 50]]
if not all(len(values) == 1 for values in hashes) or hashes[0] != hashes[1]:
    raise SystemExit('Card flip fixture hashes are missing or differ between zoom cases')
print('CARD_FLIP_FIXTURE_HASH_MATCH ' + hashes[0][0])
PY
# Never read/write the product's preference domain. This unique domain belongs
# only to the app just built; both normal and reduced-motion modes are local to it.
defaults delete "$AUDIT_BUNDLE_ID" >/dev/null 2>&1 || true
if [[ "$RESULT" == 0 ]]; then echo "SEQRA_CARD_FLIP_VERIFIED"; fi
exit "$RESULT"
