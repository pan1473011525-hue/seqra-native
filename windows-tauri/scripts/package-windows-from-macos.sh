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
for tool in cargo rustup cargo-xwin makensis llvm-rc lld; do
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
  2. Install makensis/NSIS, for example with Homebrew or a user-local Homebrew checkout.
  3. Install LLVM with llvm-rc and lld, for example the official macOS Apple Silicon LLVM archive.
  4. rustup target add x86_64-pc-windows-msvc
  5. cargo install --locked cargo-xwin

Then rerun:
  npm run dist:win:mac-cross
EOF
  exit 1
fi

cd "$APP"
npm install
rustup target add "$TARGET"
npm run tauri:build -- --runner cargo-xwin --target "$TARGET" --bundles nsis

mkdir -p "$PACKAGE_DIR"
NSIS_DIR="$APP/src-tauri/target/$TARGET/release/bundle/nsis"

if [[ ! -d "$NSIS_DIR" ]]; then
  echo "No NSIS output directory found: $NSIS_DIR" >&2
  exit 1
fi

shopt -s nullglob
artifacts=("$NSIS_DIR"/*.exe)
if (( ${#artifacts[@]} == 0 )); then
  echo "No Windows installer .exe found under $NSIS_DIR" >&2
  exit 1
fi

for artifact in "${artifacts[@]}"; do
  target="$PACKAGE_DIR/Seqra-$VERSION-windows-installer.exe"
  cp -f "$artifact" "$target"
  echo "Copied $target"
done
