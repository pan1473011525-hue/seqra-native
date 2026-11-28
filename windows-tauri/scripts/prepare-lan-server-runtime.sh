#!/usr/bin/env bash
set -euo pipefail

# The LAN service is the same Node server used by macOS. This script stages a
# Windows-only runtime as a Tauri resource; it is intentionally ignored by git.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RUNTIME="$ROOT/windows-tauri/src-tauri/resources/lan-server"
CACHE="$ROOT/windows-tauri/.cache"
CONFIG="$ROOT/windows-tauri/scripts/windows-runtime.json"
NODE_VERSION="$(node -p "require(process.argv[1]).nodeVersion" "$CONFIG")"
NODE_SHA="$(node -p "require(process.argv[1]).nodeSha256" "$CONFIG")"
NODE_ARCHIVE="$CACHE/node-$NODE_VERSION-win-x64.zip"
NODE_URL="https://nodejs.org/dist/$NODE_VERSION/node-$NODE_VERSION-win-x64.zip"
SQLITE_VERSION="$(node -p "require(process.argv[1]).sqliteVersion" "$CONFIG")"
SQLITE_SHA="$(node -p "require(process.argv[1]).sqliteSha256" "$CONFIG")"
SQLITE_ARCHIVE="$CACHE/better-sqlite3-v$SQLITE_VERSION-node-v127-win32-x64.tar.gz"
SQLITE_URL="https://github.com/WiseLibs/better-sqlite3/releases/download/v$SQLITE_VERSION/better-sqlite3-v$SQLITE_VERSION-node-v127-win32-x64.tar.gz"

mkdir -p "$CACHE" "$RUNTIME/node" "$RUNTIME/server"

if [[ ! -f "$NODE_ARCHIVE" ]]; then
  curl -fsSL "$NODE_URL" -o "$NODE_ARCHIVE.partial"
  mv "$NODE_ARCHIVE.partial" "$NODE_ARCHIVE"
fi
[[ "$(shasum -a 256 "$NODE_ARCHIVE" | cut -d ' ' -f1)" == "$NODE_SHA" ]] || { echo "Node runtime checksum mismatch" >&2; exit 1; }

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
  npm ci --omit=dev --ignore-scripts
)

if [[ ! -f "$SQLITE_ARCHIVE" ]]; then
  curl -fsSL "$SQLITE_URL" -o "$SQLITE_ARCHIVE.partial"
  mv "$SQLITE_ARCHIVE.partial" "$SQLITE_ARCHIVE"
fi
[[ "$(shasum -a 256 "$SQLITE_ARCHIVE" | cut -d ' ' -f1)" == "$SQLITE_SHA" ]] || { echo "SQLite runtime checksum mismatch" >&2; exit 1; }
mkdir -p "$RUNTIME/server/node_modules/better-sqlite3/build/Release"
tar -xzf "$SQLITE_ARCHIVE" -C "$TMP"
cp "$TMP/build/Release/better_sqlite3.node" "$RUNTIME/server/node_modules/better-sqlite3/build/Release/better_sqlite3.node"

echo "Prepared Windows LAN server runtime at $RUNTIME"
