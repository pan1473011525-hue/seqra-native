#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="$ROOT/.swift-module-cache"
DERIVED_DATA="$ROOT/native-mac/build/DerivedData"
APP_PATH="$ROOT/native-mac/build/Debug/Seqra.app"
KEEP_NATIVE_APP="${KEEP_NATIVE_APP:-0}"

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
  "$APP_PATH"

if [[ "$KEEP_NATIVE_APP" != "1" ]]; then
  rm -rf "$APP_PATH"
  echo "Cleaned Debug app bundle: $APP_PATH"
else
  echo "Kept Debug app bundle: $APP_PATH"
fi
