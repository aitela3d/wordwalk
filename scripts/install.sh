#!/bin/bash
# Builds Wordwalk in Release and installs it to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

LOG_DIR=build/logs
mkdir -p "$LOG_DIR"

echo "==> XcodeGen"
xcodegen generate --quiet

echo "==> Building Release"
if ! xcodebuild -project Wordwalk.xcodeproj -scheme Wordwalk -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData.noindex -allowProvisioningUpdates \
    build > "$LOG_DIR/release.log" 2>&1; then
    grep -E "error:" "$LOG_DIR/release.log" | head -20 || true
    echo "Release build FAILED. Full log: $LOG_DIR/release.log"
    exit 1
fi

APP="build/DerivedData.noindex/Build/Products/Release/Wordwalk.app"
DEST="/Applications/Wordwalk.app"

if pgrep -x Wordwalk > /dev/null; then
    echo "==> Quitting the running Wordwalk"
    osascript -e 'tell application id "app.wordwalk.Wordwalk" to quit' || true
    for _ in $(seq 1 20); do
        pgrep -x Wordwalk > /dev/null || break
        sleep 0.25
    done
fi

echo "==> Installing to $DEST"
rm -rf "$DEST"
ditto "$APP" "$DEST"
# Register with Launch Services so Launchpad and Spotlight pick up the new copy.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" || true

# Only the installed copy stays on this Mac (D-051).
scripts/clean_builds.sh

echo "Installed $(defaults read "$DEST/Contents/Info" CFBundleShortVersionString) to $DEST"
