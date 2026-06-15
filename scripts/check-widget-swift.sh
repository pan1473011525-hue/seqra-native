#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

xcrun swiftc \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx14.0 \
  -parse-as-library \
  -typecheck \
  "$ROOT/native/WorkPlannerWidget/WorkPlannerWidget.swift"
