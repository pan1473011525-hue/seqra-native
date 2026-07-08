#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP="$ROOT/windows-tauri"
PACKAGE_DIR="$ROOT/安装包"
VERSION="$(node -p "require('$APP/package.json').version")"
TARGET="x86_64-pc-windows-msvc"
LOCAL_HOMEBREW="/Users/monarch/.homebrew"
LOCAL_LLVM="/Users/monarch/.local/toolchains/LLVM-22.1.6-macOS-ARM64"

export PATH="$APP/scripts/toolbin:/Users/monarch/.cargo/bin:$LOCAL_HOMEBREW/bin:$LOCAL_LLVM/bin:$PATH"
export NSISDIR="${NSISDIR:-$LOCAL_HOMEBREW/share/nsis}"
export CARGO_HTTP_MULTIPLEXING="${CARGO_HTTP_MULTIPLEXING:-false}"
export CARGO_HTTP_TIMEOUT="${CARGO_HTTP_TIMEOUT:-120}"

missing=()
for tool in cargo rustup cargo-xwin llvm-rc lld; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    missing+=("$tool")
  fi
done

if (( ${#missing[@]} > 0 )); then
  printf 'Missing required tools for Tauri Windows cross-build on macOS:\n' >&2
  printf '  - %s\n' "${missing[@]}" >&2
  cat >&2 <<'EOF'

Install route on macOS:
  1. Install Rust: https://rustup.rs/
  2. Install LLVM with llvm-rc and lld, for example the official macOS Apple Silicon LLVM archive.
  3. rustup target add x86_64-pc-windows-msvc
  4. cargo install --locked cargo-xwin

Then rerun:
  npm run dist:win:mac-cross
EOF
  exit 1
fi

cd "$APP"
npm install
rustup target add "$TARGET"

# Tauri production build (cross-compile via cargo-xwin, skip NSIS/MSI — makensis broken on macOS 26)
npm run tauri:build -- --runner cargo-xwin --target "$TARGET" --no-bundle

# Tauri places the production exe at the target root
TAURI_EXE="$APP/src-tauri/target/$TARGET/release/seqra-windows-tauri.exe"

if [[ ! -f "$TAURI_EXE" ]]; then
  echo "No Tauri production exe found: $TAURI_EXE" >&2
  exit 1
fi

mkdir -p "$PACKAGE_DIR"
cp -f "$TAURI_EXE" "$PACKAGE_DIR/Seqra-$VERSION-windows-x86_64.exe"
echo "Copied $PACKAGE_DIR/Seqra-$VERSION-windows-x86_64.exe"

# Also try NSIS if makensis is available (optional, non-fatal)
if command -v makensis >/dev/null 2>&1; then
  NSIS_DIR="$APP/src-tauri/target/$TARGET/release/bundle/nsis"
  shopt -s nullglob
  nsis_artifacts=("$NSIS_DIR"/*.exe)
  if (( ${#nsis_artifacts[@]} > 0 )); then
    for artifact in "${nsis_artifacts[@]}"; do
      cp -f "$artifact" "$PACKAGE_DIR/Seqra-$VERSION-windows-installer.exe"
      echo "Copied installer: $PACKAGE_DIR/Seqra-$VERSION-windows-installer.exe"
    done
  fi
  shopt -u nullglob
fi
