#!/usr/bin/env bash
set -euo pipefail

# The LAN service is the same Node server used by macOS. This script stages a
# Windows-only runtime as a Tauri resource; it is intentionally ignored by git.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RUNTIME="$ROOT/windows-tauri/src-tauri/resources/lan-server"
CACHE="$ROOT/windows-tauri/.cache"
NODE_VERSION="v22.14.0"
NODE_ARCHIVE="$CACHE/node-$NODE_VERSION-win-x64.zip"
NODE_URL="https://nodejs.org/dist/$NODE_VERSION/node-$NODE_VERSION-win-x64.zip"
SQLITE_VERSION="11.10.0"
SQLITE_ARCHIVE="$CACHE/better-sqlite3-v$SQLITE_VERSION-node-v127-win32-x64.tar.gz"
SQLITE_URL="https://github.com/WiseLibs/better-sqlite3/releases/download/v$SQLITE_VERSION/better-sqlite3-v$SQLITE_VERSION-node-v127-win32-x64.tar.gz"

mkdir -p "$CACHE" "$RUNTIME/node" "$RUNTIME/server"

if [[ ! -f "$NODE_ARCHIVE" ]]; then
  curl -fsSL "$NODE_URL" -o "$NODE_ARCHIVE"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unzip -q "$NODE_ARCHIVE" -d "$TMP"
cp "$TMP/node-$NODE_VERSION-win-x64/node.exe" "$RUNTIME/node/node.exe"

rsync -a --delete \
  --exclude data \
  --exclude node_modules \
  --exclude .DS_Store \
  "$ROOT/server/" "$RUNTIME/server/"

# npm downloads the Windows prebuilt better-sqlite3 binary when available.
# No server source or dependency tree is committed into the repository.
rm -rf "$RUNTIME/server/node_modules"
(
  cd "$RUNTIME/server"
  npm ci --omit=dev
)

if [[ ! -f "$SQLITE_ARCHIVE" ]]; then
  curl -fsSL "$SQLITE_URL" -o "$SQLITE_ARCHIVE"
fi
mkdir -p "$RUNTIME/server/node_modules/better-sqlite3/build/Release"
tar -xzf "$SQLITE_ARCHIVE" -C "$TMP"
cp "$TMP/build/Release/better_sqlite3.node" "$RUNTIME/server/node_modules/better-sqlite3/build/Release/better_sqlite3.node"

echo "Prepared Windows LAN server runtime at $RUNTIME"
