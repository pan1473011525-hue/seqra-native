#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-frame-capture.XXXXXX)"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$WORK" \
  "$WORK/DerivedData/Build" "$WORK/DerivedData/ModuleCache.noindex" \
  "$WORK/DerivedData/Index.noindex" "$WORK/DerivedData/SDKStatCaches.noindex" \
  "$WORK/DerivedData/SDKExplicitPrecompiledModules" "$WORK/DerivedData/CompilationCache.noindex"
AUDIT_BUNDLE_ID="com.seqra.audit.frames.$(basename "$WORK" | tr '[:upper:]' '[:lower:]')"
MODE=after
BASELINE=""
if [[ $# -gt 0 ]]; then
  if [[ $# != 2 || "$1" != --baseline ]]; then
    echo "Usage: $0 [--baseline <git-ref>]" >&2
    exit 2
  fi
  MODE=before
  BASELINE="$2"
fi
mkdir -p "$WORK/source" "$WORK/home" "$WORK/data"
echo "Frame capture evidence: $WORK"
echo "Run this check without other GUI tests: it opens an isolated native window."
if [[ -n "$BASELINE" ]]; then
  git -C "$ROOT" archive "$BASELINE" native-mac | tar -x -C "$WORK/source"
else
  rsync -a --exclude build --exclude xcuserdata "$ROOT/native-mac/" "$WORK/source/native-mac/"
fi
FIXTURE="$ROOT/native-mac/Tests/Manual/FrameCaptureAudit.swift"
shasum -a 256 "$FIXTURE" | tee "$WORK/fixture.sha256"
# Add runtime observation only in the disposable app copy. This does not assert
# source spelling or emulate the behavior: the real modifier and card still run.
python3 - "$WORK/source" "$FIXTURE" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
fixture = Path(sys.argv[2]).read_text()
p = root / 'native-mac/Seqra/GlassWorkspace.swift'
s = p.read_text()

def replace_once(text, old, new):
    if text.count(old) != 1:
        raise SystemExit('Frame instrumentation no longer matches the implementation; update the observer before running.')
    return text.replace(old, new, 1)

s = replace_once(s,
    '        value.merge(nextValue(), uniquingKeysWith: { _, next in next })',
    '        let next = nextValue()\n        GlassFrameAuditMetrics.reduce(next.count)\n        value.merge(next, uniquingKeysWith: { _, next in next })')
if 'struct TaskSourceFrames: PreferenceKey' in s:
    s = replace_once(s,
        '        background(GeometryReader { proxy in\n            Color.clear.preference',
        '        background(GeometryReader { proxy in\n            let _ = GlassFrameAuditMetrics.geometryRead()\n            Color.clear.preference')
    s = replace_once(s,
        '.onPreferenceChange(TaskSourceFrames.self) { frames = $0 }',
        '.onPreferenceChange(TaskSourceFrames.self) { GlassFrameAuditMetrics.publish($0.count); frames = $0 }')
elif 'struct TaskSourceAnchors: PreferenceKey' in s:
    projection = 'proxy[$0.bounds]' if 'proxy[$0.bounds]' in s else 'proxy[$0]'
    s = replace_once(s,
        'anchors[id].map { ' + projection + ' }',
        'anchors[id].map { GlassFrameAuditMetrics.resolve(); return ' + projection + ' }')
else:
    raise SystemExit('Unrecognized source geometry implementation; update the runtime observer.')
lines = s.splitlines(keepends=True)
capture_lines = [i for i, line in enumerate(lines) if 'source = ' in line and ('frames[id]' in line or 'anchors[id]' in line)]
if len(capture_lines) != 1:
    raise SystemExit('Expected one source capture point for the runtime observer.')
i = capture_lines[0]
indent = lines[i][:len(lines[i]) - len(lines[i].lstrip())]
lines.insert(i + 1, indent + 'GlassFrameAuditMetrics.captured(id, source)\n')
s = ''.join(lines)
s = replace_once(s,
    '        closing = true\n        NSApp.keyWindow?.makeFirstResponder(nil)',
    '        if let id = presented?.id { GlassFrameAuditMetrics.closing(id, source) }\n        closing = true\n        NSApp.keyWindow?.makeFirstResponder(nil)')
p.write_text(s)
p = root / 'native-mac/Seqra/CoreReliabilityTests.swift'
s = p.read_text()
s = replace_once(s,
    '        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }',
    '''        if ProcessInfo.processInfo.arguments.contains("--seqra-frame-audit") {
            do { try await verifyFrameCaptureAudit(); print("SEQRA_FRAME_AUDIT_PASSED"); exit(0) }
            catch { print("SEQRA_FRAME_AUDIT_FAILED: \\(error)"); exit(1) }
        }
        do { try await suite(); print("SEQRA_MAC_CORE_TESTS_PASSED"); exit(0) }''')
end = s.rfind('#endif')
if end == -1:
    raise SystemExit('CoreReliabilityTests DEBUG boundary missing.')
p.write_text(s[:end] + fixture + '\n' + s[end:])
PY
xcodebuild -project "$WORK/source/native-mac/Seqra.xcodeproj" -scheme Seqra -configuration Debug \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$AUDIT_BUNDLE_ID" build > "$WORK/build.log" 2>&1 || {
    tail -n 100 "$WORK/build.log"
    exit 1
  }
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$WORK/DerivedData/Build/Products/Debug/Seqra.app/Contents/Info.plist")" == "$AUDIT_BUNDLE_ID" ]]
open -n -W "$WORK/DerivedData/Build/Products/Debug/Seqra.app" \
  --env "CFFIXED_USER_HOME=$WORK/home" --env "SEQRA_DATA_DIR=$WORK/data" \
  --env "SEQRA_FRAME_AUDIT_MODE=$MODE" \
  --stdout "$WORK/tests.log" --stderr "$WORK/errors.log" \
  --args --seqra-core-tests --seqra-frame-audit
cat "$WORK/tests.log"
rg -q '^SEQRA_FRAME_AUDIT_PASSED$' "$WORK/tests.log"
# CFFIXED_USER_HOME isolates Foundation paths; cfprefsd also needs a distinct
# bundle identifier. Verify and then remove only this run's unique audit domain.
ACTUAL_MARKER="$(defaults read "$AUDIT_BUNDLE_ID" SeqraFrameCaptureAudit)"
if [[ "$ACTUAL_MARKER" != "frame-capture:$AUDIT_BUNDLE_ID" ]]; then
  echo "Unexpected audit preference marker; isolation verification failed." >&2
  exit 1
fi
printf '%s\n' "E5_PREFERENCE_DOMAIN_VERIFIED $AUDIT_BUNDLE_ID" | tee "$WORK/preference-domain.log"
defaults delete "$AUDIT_BUNDLE_ID"
echo "SEQRA_FRAME_CAPTURE_VERIFIED"
