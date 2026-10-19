#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# Each run owns a private build area. Keep its logs after all intermediates are
# removed; never clean a reused directory containing another run's installer.
PACKAGE_WORK="$(mktemp -d /tmp/seqra-mac-package.XXXXXX)"
PACKAGE_WORK="$(cd "$PACKAGE_WORK" && pwd -P)"
RUN_LOG="$PACKAGE_WORK/package.log"
exec > >(tee -a "$RUN_LOG") 2>&1
echo "Package evidence: $RUN_LOG"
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
DELIVERY_HELPER="$ROOT/scripts/mac-package-delivery.py"
NODE_SOURCE="${NODE_SOURCE:-$HOME/.local/bin/node}"
source "$ROOT/scripts/mac-artifact-cleanup.sh"
seqra_register_cleanup "$PACKAGE_WORK" \
  "$PRODUCTS_ROOT" "$OBJ_ROOT" "$MODULE_CACHE" "$STAGING" \
  "$DERIVED_DATA/Build" "$DERIVED_DATA/ModuleCache.noindex" \
  "$DERIVED_DATA/Index.noindex" "$DERIVED_DATA/SDKStatCaches.noindex" \
  "$DERIVED_DATA/SDKExplicitPrecompiledModules" "$DERIVED_DATA/CompilationCache.noindex"

# Resolve through Git's common directory so managed worktrees deliver into the
# primary project's 安装包. Collision refusal happens before building anything.
DMG_PATH="$(/usr/bin/python3 -I "$DELIVERY_HELPER" destination --source-root "$ROOT" --version "$VERSION")"
echo "Installer destination: $DMG_PATH"
"$NODE_SOURCE" "$ROOT/scripts/verify-version.cjs"
mkdir -p "$MODULE_CACHE" "$DERIVED_DATA"
# Build intermediates stay in PACKAGE_WORK; the delivery helper also owns any
# exclusive cross-volume .partial file until atomic publication.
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

mkdir -p "$STAGING"
ditto "$APP_PATH" "$STAGING/$INSTALL_APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

# The delivery helper owns only its registered temporary DMG and any exclusive
# cross-volume .partial file. Shared cleanup still refuses all DMGs. Running it
# as the cleanup relay lets interruption stop hdiutil before cleaning app/cache.
/usr/bin/python3 -I "$DELIVERY_HELPER" deliver --source-root "$ROOT" --version "$VERSION" --work-root "$PACKAGE_WORK" &
SEQRA_CLEANUP_RELAY_PID=$!
wait "$SEQRA_CLEANUP_RELAY_PID"
SEQRA_CLEANUP_RELAY_PID=""

echo "$DMG_PATH"
