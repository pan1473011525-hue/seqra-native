#!/usr/bin/env bash
set -euo pipefail

ANDROID_CMDLINE_VERSION="14742923"
GRADLE_VERSION="8.9"
ANDROID_API_LEVEL="35"
ANDROID_BUILD_TOOLS_VERSION="35.0.0"

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "Unsupported arch: $ARCH. This installer currently expects Apple Silicon arm64." >&2
  exit 1
fi

LOCAL_BIN="$HOME/.local/bin"
JDK_ROOT="$HOME/.local/share/jdks"
JDK_LINK="$JDK_ROOT/temurin-17"
ANDROID_HOME_DIR="$HOME/Library/Android/sdk"
GRADLE_ROOT="$HOME/.local/opt"
GRADLE_DIR="$GRADLE_ROOT/gradle-$GRADLE_VERSION"
ZSHRC="$HOME/.zshrc"
ZPROFILE="$HOME/.zprofile"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

download() {
  local url="$1"
  local output="$2"
  echo "Downloading: $url"
  curl -L --fail --retry 3 --retry-delay 2 -o "$output" "$url"
}

mkdir -p "$LOCAL_BIN" "$JDK_ROOT" "$ANDROID_HOME_DIR" "$GRADLE_ROOT" "$HOME/.gradle"

JDK_ARCHIVE="$TMP_DIR/temurin-17.tar.gz"
download "https://api.adoptium.net/v3/binary/latest/17/ga/mac/aarch64/jdk/hotspot/normal/eclipse?project=jdk" "$JDK_ARCHIVE"
rm -rf "$TMP_DIR/jdk" "$JDK_LINK"
mkdir -p "$TMP_DIR/jdk"
tar -xzf "$JDK_ARCHIVE" -C "$TMP_DIR/jdk" --strip-components=1
mv "$TMP_DIR/jdk" "$JDK_LINK"

ANDROID_TOOLS_ZIP="$TMP_DIR/commandlinetools-mac.zip"
download "https://dl.google.com/android/repository/commandlinetools-mac-${ANDROID_CMDLINE_VERSION}_latest.zip" "$ANDROID_TOOLS_ZIP"
rm -rf "$TMP_DIR/android-cmdline" "$ANDROID_HOME_DIR/cmdline-tools/latest"
mkdir -p "$TMP_DIR/android-cmdline" "$ANDROID_HOME_DIR/cmdline-tools"
unzip -q "$ANDROID_TOOLS_ZIP" -d "$TMP_DIR/android-cmdline"
mv "$TMP_DIR/android-cmdline/cmdline-tools" "$ANDROID_HOME_DIR/cmdline-tools/latest"

GRADLE_ZIP="$TMP_DIR/gradle.zip"
download "https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip" "$GRADLE_ZIP"
rm -rf "$GRADLE_DIR" "$TMP_DIR/gradle"
mkdir -p "$TMP_DIR/gradle"
unzip -q "$GRADLE_ZIP" -d "$TMP_DIR/gradle"
mv "$TMP_DIR/gradle/gradle-${GRADLE_VERSION}" "$GRADLE_DIR"
ln -sfn "$GRADLE_DIR/bin/gradle" "$LOCAL_BIN/gradle"

export JAVA_HOME="$JDK_LINK/Contents/Home"
export ANDROID_HOME="$ANDROID_HOME_DIR"
export ANDROID_SDK_ROOT="$ANDROID_HOME_DIR"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$LOCAL_BIN:$PATH"

set +o pipefail
yes | sdkmanager --licenses >/dev/null
set -o pipefail
sdkmanager \
  "platform-tools" \
  "platforms;android-${ANDROID_API_LEVEL}" \
  "build-tools;${ANDROID_BUILD_TOOLS_VERSION}"

ENV_BLOCK_START="# >>> seqra android build env >>>"
ENV_BLOCK_END="# <<< seqra android build env <<<"
ENV_BLOCK="$(cat <<EOF
$ENV_BLOCK_START
export JAVA_HOME="\$HOME/.local/share/jdks/temurin-17/Contents/Home"
export ANDROID_HOME="\$HOME/Library/Android/sdk"
export ANDROID_SDK_ROOT="\$ANDROID_HOME"
export PATH="\$JAVA_HOME/bin:\$ANDROID_HOME/cmdline-tools/latest/bin:\$ANDROID_HOME/platform-tools:\$HOME/.local/bin:\$PATH"
$ENV_BLOCK_END
EOF
)"

write_env_block() {
  local target="$1"
  touch "$target"
  if grep -qF "$ENV_BLOCK_START" "$target"; then
    python3 - "$target" "$ENV_BLOCK_START" "$ENV_BLOCK_END" "$ENV_BLOCK" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
start = sys.argv[2]
end = sys.argv[3]
block = sys.argv[4]
text = path.read_text()
start_index = text.index(start)
end_index = text.index(end, start_index) + len(end)
path.write_text(text[:start_index] + block + text[end_index:])
PY
  else
    {
      printf "\n"
      printf "%s\n" "$ENV_BLOCK"
    } >> "$target"
  fi
}

write_env_block "$ZSHRC"
write_env_block "$ZPROFILE"

cat > "$PWD/android/local.properties" <<EOF
sdk.dir=$ANDROID_HOME_DIR
EOF

echo
echo "Android build environment installed."
echo "JAVA_HOME=$JAVA_HOME"
echo "ANDROID_HOME=$ANDROID_HOME"
echo "Gradle=$("$LOCAL_BIN/gradle" --version | grep -m 1 '^Gradle ')"
echo "sdkmanager=$("$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --version)"
