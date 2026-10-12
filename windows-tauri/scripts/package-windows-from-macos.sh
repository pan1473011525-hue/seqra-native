#!/usr/bin/env bash
# Cross-package the Windows Seqra client (portable exe + NSIS installer) from macOS.
#
# Known macOS quirk: NSIS (makensis) crashes with `std::bad_alloc` when the
# generated installer.nsi embeds non-ASCII (e.g. Chinese) absolute paths — which
# happens whenever this repo lives under a path like /Users/x/工作快速排期.
# Workaround: build inside an ASCII mirror directory (~/seqra-build) so Tauri
# emits pure-ASCII paths, then copy the artifacts back. makensis itself must be
# NSIS 3.11 invoked through the python launcher at ~/.homebrew/bin/makensis
# (3.12 and plain exec crash on this host; the wrapper is installed separately).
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
  5. NSIS 3.11 + python launcher wrapper at ~/.homebrew/bin/makensis (see
     docs/Seqra-Windows-vs-Mac-Audit-Report.md §8, "NSIS 交叉打包修复")

Then rerun:
  npm run dist:win:mac-cross
EOF
  exit 1
fi

# ── ASCII mirror (NSIS crashes on non-ASCII paths in installer.nsi) ──────
needs_ascii_mirror() {
  printf '%s' "$1" | LC_ALL=C grep -q '[^ -~]'
}
BUILD_APP="$APP"
if needs_ascii_mirror "$ROOT"; then
  ASCII_ROOT="${ASCII_ROOT:-${TMPDIR:-/tmp}/seqra-windows-build}"
  MIRROR="$ASCII_ROOT/windows-tauri"
  echo "[pack] project path contains non-ASCII chars -> building in ASCII mirror: $MIRROR"
  mkdir -p "$ASCII_ROOT"
  if [[ ! -d "$MIRROR" ]]; then
    # APFS clone (copy-on-write, fast); fall back to plain copy elsewhere.
    cp -cR "$APP" "$MIRROR" 2>/dev/null || cp -R "$APP" "$MIRROR"
  else
    rsync -a --delete --exclude '.git' --exclude 'target' --exclude 'node_modules' --exclude '.cache' --exclude 'dist' "$APP/" "$MIRROR/"
  fi
  # prepare-lan-server-runtime.sh (run inside the mirror) syncs $ROOT/server
  # into the embedded LAN server copy, so the shared server sources must be
  # mirrored too.
  if [[ -d "$ROOT/server" ]]; then
    rsync -a --delete \
      --exclude '.git' --exclude node_modules --exclude data --exclude '.DS_Store' \
      "$ROOT/server/" "$ASCII_ROOT/server/"
  fi
  BUILD_APP="$MIRROR"
fi

cd "$BUILD_APP"
npm ci
"$BUILD_APP/scripts/prepare-lan-server-runtime.sh"
rustup target add "$TARGET"

# A failed production build must not publish artifacts left by a prior build.
npm run tauri:build -- --runner cargo-xwin --target "$TARGET"

# Tauri places the production exe at the target root
TAURI_EXE="$BUILD_APP/src-tauri/target/$TARGET/release/seqra-windows-tauri.exe"

if [[ ! -f "$TAURI_EXE" ]]; then
  echo "No Tauri production exe found: $TAURI_EXE" >&2
  exit 1
fi

mkdir -p "$PACKAGE_DIR"
# A portable client needs the embedded Node service resources as well as the exe.
PORTABLE_DIR="$PACKAGE_DIR/Seqra-$VERSION-windows-portable"
mkdir -p "$PORTABLE_DIR/resources/lan-server"
cp -f "$TAURI_EXE" "$PORTABLE_DIR/Seqra.exe"
rsync -a --delete "$BUILD_APP/src-tauri/resources/lan-server/" "$PORTABLE_DIR/resources/lan-server/"
PORTABLE="$PACKAGE_DIR/Seqra-$VERSION-windows-portable.zip"
python3 - "$PORTABLE_DIR" "$PORTABLE" <<'PYZIP'
from pathlib import Path
import sys, zipfile
source, target = Path(sys.argv[1]), Path(sys.argv[2])
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(source.rglob("*")):
        if path.is_file():
            archive.write(path, path.relative_to(source.parent))
PYZIP
echo "Created portable package: $PORTABLE"

NSIS_DIR="$BUILD_APP/src-tauri/target/$TARGET/release/bundle/nsis"
NSIS_ARTIFACT="$NSIS_DIR/Seqra_${VERSION}_x64-setup.exe"
if [[ ! -f "$NSIS_ARTIFACT" ]]; then
  echo "Tauri build completed, but no $VERSION NSIS installer was found under $NSIS_DIR" >&2
  exit 1
fi

INSTALLER="$PACKAGE_DIR/Seqra-$VERSION-windows-installer.exe"
cp -f "$NSIS_ARTIFACT" "$INSTALLER"
echo "Copied installer: $INSTALLER"
