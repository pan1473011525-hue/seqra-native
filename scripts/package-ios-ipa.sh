#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_ROOT="$ROOT/seqra-ios"
PROJECT="$IOS_ROOT/Seqra-iOS.xcodeproj"
DERIVED_DATA="$IOS_ROOT/build/ReleaseDerivedData"
PACKAGE_WORK="$IOS_ROOT/build/ipa-package"
APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/Seqra-iOS.app"
OUTPUT_DIR="$ROOT/安装包"
VERSION="$(awk -F' = ' '/MARKETING_VERSION =/ { gsub(";", "", $2); print $2; exit }' "$PROJECT/project.pbxproj")"
BUILD="$(awk -F' = ' '/CURRENT_PROJECT_VERSION =/ { gsub(";", "", $2); print $2; exit }' "$PROJECT/project.pbxproj")"
IPA_PATH="$OUTPUT_DIR/Seqra-iOS-$VERSION.ipa"

rm -rf "$DERIVED_DATA" "$PACKAGE_WORK" "$IPA_PATH"
mkdir -p "$PACKAGE_WORK/Payload" "$OUTPUT_DIR"

xcodebuild \
  -project "$PROJECT" \
  -scheme Seqra-iOS \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  build

if [[ ! -d "$APP_PATH" ]]; then
  echo "Release app was not produced at $APP_PATH" >&2
  exit 1
fi

ACTUAL_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist")"
ACTUAL_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Info.plist")"
if [[ "$ACTUAL_VERSION" != "$VERSION" || "$ACTUAL_BUILD" != "$BUILD" ]]; then
  echo "Unexpected iOS version: $ACTUAL_VERSION ($ACTUAL_BUILD), expected $VERSION ($BUILD)." >&2
  exit 1
fi

ditto "$APP_PATH" "$PACKAGE_WORK/Payload/Seqra-iOS.app"
(
  cd "$PACKAGE_WORK"
  /usr/bin/zip -qry "$IPA_PATH" Payload
)

/usr/bin/unzip -tq "$IPA_PATH"
rm -rf "$PACKAGE_WORK"

echo "$IPA_PATH"
echo "Signing: unsigned (CODE_SIGNING_ALLOWED=NO; requires provisioning/signing before device installation)"
