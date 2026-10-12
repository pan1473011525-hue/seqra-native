#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/seqra-data-isolation.XXXXXX)"
mkdir -p "$WORK/home"
cat > "$WORK/Probe.swift" <<'SWIFT'
import Foundation
@main struct Probe {
    static func main() throws {
        let value: [String: Any] = ["environment": AppBrand.syncServerEnvironment,
            "data": AppBrand.supportDirectoryURL.path, "logs": AppBrand.syncLogDirectoryURL.path]
        print(String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self))
    }
}
SWIFT
xcrun swiftc -swift-version 6 -D DEBUG "$ROOT/native-mac/Seqra/AppBrand.swift" "$WORK/Probe.swift" -o "$WORK/debug-probe"
xcrun swiftc -swift-version 6 "$ROOT/native-mac/Seqra/AppBrand.swift" "$WORK/Probe.swift" -o "$WORK/release-probe"
"$WORK/release-probe" > "$WORK/release-default.json"
CFFIXED_USER_HOME="$WORK/home" "$WORK/debug-probe" > "$WORK/debug.json"
CFFIXED_USER_HOME="$WORK/home" "$WORK/release-probe" > "$WORK/release.json"
node "$ROOT/server/scripts/verify-v2-data-isolation.js" "$WORK"
echo "Data isolation evidence: $WORK"
