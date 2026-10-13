#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PACKAGE_WORK="$ROOT/native-mac/build/package-work"
MODULE_CACHE="$PACKAGE_WORK/module-cache"
DERIVED_DATA="$PACKAGE_WORK/DerivedData"
OBJ_ROOT="$PACKAGE_WORK/Intermediates"
PRODUCTS_ROOT="$PACKAGE_WORK/Products"
CONFIGURATION="Release"
APP_NAME="Seqra"
INSTALL_APP_NAME="序格"
# CFBundleShortVersionString must remain a numeric Apple version; the app's
# product label carries the development suffix used in the DMG filename.
VERSION="$(awk -F'"' '/static let version =/ { print $2; exit }' "$ROOT/native-mac/Seqra/AppBrand.swift")"
APP_PATH="$PRODUCTS_ROOT/$CONFIGURATION/$APP_NAME.app"
STAGING="$PACKAGE_WORK/dmg-staging"
OUTPUT_DIR="$ROOT/安装包"
DMG_PATH="$OUTPUT_DIR/$INSTALL_APP_NAME-$VERSION-arm64.dmg"
NODE_SOURCE="${NODE_SOURCE:-$HOME/.local/bin/node}"
"$NODE_SOURCE" "$ROOT/scripts/verify-version.cjs"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$ROOT/native-mac/build" \
  "$PRODUCTS_ROOT" "$OBJ_ROOT" "$MODULE_CACHE" "$STAGING" \
  "$DERIVED_DATA/Build" "$DERIVED_DATA/ModuleCache.noindex" \
  "$DERIVED_DATA/Index.noindex" "$DERIVED_DATA/SDKStatCaches.noindex" \
  "$DERIVED_DATA/SDKExplicitPrecompiledModules" "$DERIVED_DATA/CompilationCache.noindex"

seqra_cleanup_registered
rm -f "$DMG_PATH"
mkdir -p "$MODULE_CACHE" "$DERIVED_DATA" "$OUTPUT_DIR"
# All packaging intermediates are confined to PACKAGE_WORK and removed below.
# Do not delete Xcode's global DerivedData: it can contain unrelated projects.

xcodebuild \
  -project "$ROOT/native-mac/Seqra.xcodeproj" \
  -scheme Seqra \
  -configuration "$CONFIGURATION" \
  -derivedDataPath "$DERIVED_DATA" \
  SYMROOT="$PRODUCTS_ROOT" \
  OBJROOT="$OBJ_ROOT" \
  CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" \
  CODE_SIGNING_ALLOWED=NO \
  build

RESOURCES="$APP_PATH/Contents/Resources"
rm -rf "$RESOURCES/sync-server" "$RESOURCES/node"
mkdir -p "$RESOURCES/sync-server" "$RESOURCES/node/bin"
rsync -a \
  --exclude data \
  --exclude node_modules \
  --exclude ".DS_Store" \
  "$ROOT/server/" \
  "$RESOURCES/sync-server/"

# Packaging is source-only: an installer must never ship a developer's local
# database, WAL, JSON export, or backup by accident.
if find "$APP_PATH" -type f \( -name '*.sqlite' -o -name '*.sqlite-wal' -o -name '*.sqlite-shm' -o -name 'native-planner*.json' \) -print -quit | grep -q .; then
  echo "Refusing to package local planner data into the app bundle." >&2
  exit 1
fi
NODE_REALPATH="$(realpath "$NODE_SOURCE")"
ditto "$NODE_REALPATH" "$RESOURCES/node/bin/node"
chmod +x "$RESOURCES/node/bin/node"

# Install the lockfile's production dependencies with the very Node runtime we
# ship. In particular, better-sqlite3 must match this runtime's native ABI.
NPM_SOURCE="${NPM_SOURCE:-$(dirname "$NODE_SOURCE")/npm}"
NPM_REALPATH="$(realpath "$NPM_SOURCE")"
(cd "$RESOURCES/sync-server" && PATH="$RESOURCES/node/bin:$PATH" \
  "$RESOURCES/node/bin/node" "$NPM_REALPATH" ci --omit=dev --no-audit --no-fund)
"$RESOURCES/node/bin/node" "$ROOT/scripts/verify-packaged-sync.cjs" "$RESOURCES"
"$RESOURCES/node/bin/node" "$ROOT/scripts/verify-sync-lifecycle.cjs" "$RESOURCES/sync-server" "$RESOURCES/node/bin/node"


codesign \
  --force \
  --deep \
  --sign - \
  "$APP_PATH"

rm -f "$DMG_PATH"
mkdir -p "$STAGING"
ditto "$APP_PATH" "$STAGING/$INSTALL_APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "$INSTALL_APP_NAME" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

hdiutil verify "$DMG_PATH"

echo "$DMG_PATH"
