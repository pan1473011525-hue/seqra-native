#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="$ROOT/.swift-module-cache"
DERIVED_DATA="$ROOT/native-mac/build/DerivedData"
CONFIGURATION="Release"
APP_NAME="Seqra"
INSTALL_APP_NAME="序格"
VERSION="1.4.1"
APP_PATH="$ROOT/native-mac/build/$CONFIGURATION/$APP_NAME.app"
STAGING="$ROOT/native-mac/build/dmg-staging"
OUTPUT_DIR="$ROOT/安装包"
DMG_PATH="$OUTPUT_DIR/$APP_NAME-$VERSION-arm64.dmg"
DEBUG_APP_PATH="$ROOT/native-mac/build/Debug/$APP_NAME.app"
NODE_SOURCE="${NODE_SOURCE:-$HOME/.local/bin/node}"

mkdir -p "$MODULE_CACHE" "$DERIVED_DATA" "$OUTPUT_DIR"

xcodebuild \
  -project "$ROOT/native-mac/Seqra.xcodeproj" \
  -scheme Seqra \
  -configuration "$CONFIGURATION" \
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

rm -rf "$STAGING" "$DMG_PATH"
mkdir -p "$STAGING"
ditto "$APP_PATH" "$STAGING/$INSTALL_APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

hdiutil verify "$DMG_PATH"

rm -rf "$STAGING" "$APP_PATH" "$DEBUG_APP_PATH"
echo "$DMG_PATH"
