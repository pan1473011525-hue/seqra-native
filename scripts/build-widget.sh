#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

xcodebuild \
  -project "$ROOT/native/WorkPlannerWidget.xcodeproj" \
  -target WorkPlannerWidget \
  -configuration Release \
  SYMROOT="$ROOT/native/build" \
  OBJROOT="$ROOT/native/build/Intermediates" \
  CODE_SIGNING_ALLOWED=NO \
  build

codesign \
  --force \
  --sign - \
  --entitlements "$ROOT/native/WorkPlannerWidget/WorkPlannerWidget.entitlements" \
  "$ROOT/native/build/Release/WorkPlannerWidget.appex"
