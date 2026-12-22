#!/bin/bash
# Builds a downloadable Wordwalk.dmg for a GitHub release.
# The app is ad-hoc signed (no Apple Developer account, so not notarized): on first launch the
# user confirms it once in System Settings → Privacy & Security → Open Anyway. See D-047.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=build/release
DERIVED=build/DerivedData.release.noindex
LOG_DIR=build/logs
mkdir -p "$OUT" "$LOG_DIR"

echo "==> XcodeGen"
xcodegen generate --quiet

echo "==> Building Release (ad-hoc signed)"
if ! xcodebuild -project Wordwalk.xcodeproj -scheme Wordwalk -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$DERIVED" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=debugging COPY_PHASE_STRIP=YES \
    "OTHER_SWIFT_FLAGS=\$(inherited) -file-prefix-map $PWD=." \
    build > "$LOG_DIR/release-dmg.log" 2>&1; then
    grep -E "error:" "$LOG_DIR/release-dmg.log" | head -20 || true
    echo "Release build FAILED. Full log: $LOG_DIR/release-dmg.log"
    exit 1
fi

APP="$DERIVED/Build/Products/Release/Wordwalk.app"
codesign --verify --deep --strict "$APP"

# Debug symbols name the files on this Mac, and with them the user of this Mac. Nothing of that may leave.
if grep -raqF -e "$(id -un)" -e "/Users/" "$APP"; then
    echo "Stopped: the app contains paths of this Mac:"
    grep -raolF -e "$(id -un)" -e "/Users/" "$APP"
    exit 1
fi

echo "==> Packaging"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Wordwalk.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT/Wordwalk.dmg"
hdiutil create -volname Wordwalk -srcfolder "$STAGE" -format UDZO -imagekey zlib-level=9 \
    "$OUT/Wordwalk.dmg" -quiet
hdiutil verify "$OUT/Wordwalk.dmg" -quiet

VERSION=$(defaults read "$PWD/$APP/Contents/Info" CFBundleShortVersionString)
echo "Wordwalk $VERSION → $OUT/Wordwalk.dmg"
shasum -a 256 "$OUT/Wordwalk.dmg"
scripts/clean_builds.sh
