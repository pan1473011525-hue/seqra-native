#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="$ROOT/.swift-module-cache"
DERIVED_DATA="$ROOT/native/build/DerivedData"

mkdir -p "$MODULE_CACHE"
mkdir -p "$MODULE_CACHE/org.llvm.clang/ModuleCache.noindex" "$DERIVED_DATA"

xcodebuild \
  -project "$ROOT/native/WorkPlannerWidget.xcodeproj" \
  -scheme WorkPlannerWidget \
  -configuration Release \
  -derivedDataPath "$DERIVED_DATA" \
  SYMROOT="$ROOT/native/build" \
  OBJROOT="$ROOT/native/build/Intermediates" \
  CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" \
  CODE_SIGNING_ALLOWED=NO \
  build

codesign \
  --force \
  --sign - \
  --entitlements "$ROOT/native/WorkPlannerWidget/WorkPlannerWidget.entitlements" \
  "$ROOT/native/build/Release/WorkPlannerWidget.appex"
