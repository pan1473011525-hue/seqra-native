#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="$ROOT/.swift-module-cache"
DERIVED_DATA="$ROOT/native-mac/build/DerivedData"

mkdir -p "$MODULE_CACHE" "$DERIVED_DATA"

xcodebuild \
  -project "$ROOT/native-mac/XiaomaPlanner.xcodeproj" \
  -scheme XiaomaPlanner \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA" \
  SYMROOT="$ROOT/native-mac/build" \
  OBJROOT="$ROOT/native-mac/build/Intermediates" \
  CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" \
  CODE_SIGNING_ALLOWED=NO \
  build

codesign \
  --force \
  --deep \
  --sign - \
  "$ROOT/native-mac/build/Debug/小马排期 Native.app"
