#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="$ROOT/native-mac/build/.swift-module-cache"
DERIVED_DATA="$ROOT/native-mac/build/DerivedData"
APP_PATH="$ROOT/native-mac/build/Debug/Seqra.app"
KEEP_NATIVE_APP="${KEEP_NATIVE_APP:-0}"
NODE_SOURCE="${NODE_SOURCE:-$HOME/.local/bin/node}"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$ROOT/native-mac/build" \
  "$MODULE_CACHE" "$ROOT/native-mac/build/Intermediates" \
  "$DERIVED_DATA/Build" "$DERIVED_DATA/ModuleCache.noindex" \
  "$DERIVED_DATA/Index.noindex" "$DERIVED_DATA/SDKStatCaches.noindex" \
  "$DERIVED_DATA/SDKExplicitPrecompiledModules" "$DERIVED_DATA/CompilationCache.noindex"
if [[ "$KEEP_NATIVE_APP" != "1" ]]; then
  SEQRA_CLEANUP_TARGETS+=("$ROOT/native-mac/build/Debug")
fi

mkdir -p "$MODULE_CACHE" "$DERIVED_DATA"

xcodebuild \
  -project "$ROOT/native-mac/Seqra.xcodeproj" \
  -scheme Seqra \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA" \
  SYMROOT="$ROOT/native-mac/build" \
  OBJROOT="$ROOT/native-mac/build/Intermediates" \
  CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" \
  CODE_SIGNING_ALLOWED=NO \
  build

RESOURCES="$APP_PATH/Contents/Resources"
rm -rf "$RESOURCES/sync-server" "$RESOURCES/node"
mkdir -p "$RESOURCES/sync-server" "$RESOURCES/node/bin"
rsync -a \
  --exclude data \
  --exclude ".DS_Store" \
  "$ROOT/server/" \
  "$RESOURCES/sync-server/"
NODE_REALPATH="$(realpath "$NODE_SOURCE")"
ditto "$NODE_REALPATH" "$RESOURCES/node/bin/node"
chmod +x "$RESOURCES/node/bin/node"

codesign \
  --force \
  --deep \
  --sign - \
  "$APP_PATH"

if [[ "$KEEP_NATIVE_APP" != "1" ]]; then
  echo "Debug build verified; temporary app and build caches will be cleaned on exit."
else
  echo "Kept Debug app bundle: $APP_PATH"
fi
