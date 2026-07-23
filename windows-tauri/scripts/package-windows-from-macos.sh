#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP="$ROOT/windows-tauri"
PACKAGE_DIR="$ROOT/安装包"
MAC_PROJECT="$ROOT/native-mac/Seqra.xcodeproj/project.pbxproj"
MAC_VERSION="$(sed -n 's/.*MARKETING_VERSION = \([^;]*\);/\1/p' "$MAC_PROJECT" | head -n 1)"
PACKAGE_VERSION="$(node -p "require('$APP/package.json').version")"
VERSION="$MAC_VERSION"
TARGET="x86_64-pc-windows-msvc"
LOCAL_HOMEBREW="/Users/monarch/.homebrew"
LOCAL_LLVM="/Users/monarch/.local/toolchains/LLVM-22.1.6-macOS-ARM64"

export PATH="$APP/scripts/toolbin:/Users/monarch/.cargo/bin:$LOCAL_HOMEBREW/bin:$LOCAL_LLVM/bin:$PATH"
export NSISDIR="${NSISDIR:-$LOCAL_HOMEBREW/share/nsis}"
export CARGO_HTTP_MULTIPLEXING="${CARGO_HTTP_MULTIPLEXING:-false}"
export CARGO_HTTP_TIMEOUT="${CARGO_HTTP_TIMEOUT:-120}"

if [[ -z "$MAC_VERSION" ]]; then
  echo "Could not read MARKETING_VERSION from $MAC_PROJECT" >&2
  exit 1
fi

if [[ "$PACKAGE_VERSION" != "$VERSION" ]]; then
  echo "Windows package version ($PACKAGE_VERSION) must match Mac MARKETING_VERSION ($MAC_VERSION)." >&2
  exit 1
fi

missing=()
for tool in cargo rustup cargo-xwin llvm-rc lld makensis; do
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
"$APP/scripts/prepare-lan-server-runtime.sh"
rustup target add "$TARGET"

# Tauri production build: the configured NSIS target creates the installer;
# the same build also yields the portable release executable.  On macOS NSIS
# currently returns exit code 2 for warning 5202 (OUTPUTCHARSET unsupported),
# despite writing a valid installer.  Defer the result decision until both
# artifacts have been checked below so that warning does not discard a build.
set +e
npm run tauri:build -- --runner cargo-xwin --target "$TARGET"
TAURI_BUILD_STATUS=$?
set -e

# Tauri places the production exe at the target root
TAURI_EXE="$APP/src-tauri/target/$TARGET/release/seqra-windows-tauri.exe"

if [[ ! -f "$TAURI_EXE" ]]; then
  echo "No Tauri production exe found: $TAURI_EXE" >&2
  exit 1
fi

mkdir -p "$PACKAGE_DIR"
PORTABLE="$PACKAGE_DIR/Seqra-$VERSION-windows-portable.exe"
cp -f "$TAURI_EXE" "$PORTABLE"
echo "Copied portable: $PORTABLE"

NSIS_DIR="$APP/src-tauri/target/$TARGET/release/bundle/nsis"
NSIS_ARTIFACT="$NSIS_DIR/Seqra_${VERSION}_x64-setup.exe"
if [[ ! -f "$NSIS_ARTIFACT" ]]; then
  echo "Tauri build completed, but no $VERSION NSIS installer was found under $NSIS_DIR" >&2
  exit 1
fi

INSTALLER="$PACKAGE_DIR/Seqra-$VERSION-windows-installer.exe"
cp -f "$NSIS_ARTIFACT" "$INSTALLER"
echo "Copied installer: $INSTALLER"

if (( TAURI_BUILD_STATUS != 0 )); then
  echo "Tauri/NSIS exited with status $TAURI_BUILD_STATUS after producing both artifacts; accepted known macOS NSIS warning." >&2
fi
