#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
MODULE_CACHE="$ROOT/.swift-module-cache"

mkdir -p "$MODULE_CACHE"

xcrun swiftc \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx14.0 \
  -module-cache-path "$MODULE_CACHE" \
  -parse-as-library \
  -typecheck \
  "$ROOT/native/WorkPlannerWidget/WorkPlannerWidget.swift"
