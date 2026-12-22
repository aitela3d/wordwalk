#!/bin/bash
# Removes the copies of Wordwalk.app that builds leave in build/, so that macOS shows only the installed one.
# The other scripts call it at the end. The next build makes its copy again.
set -euo pipefail
cd "$(dirname "$0")/.."
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
[ -d build ] || exit 0
find "$PWD/build" -type d -name Wordwalk.app -path '*/Build/Products/*' -prune -print0 | while IFS= read -r -d '' app; do
    "$LSREGISTER" -u "$app" > /dev/null 2>&1 || true
    rm -rf "$app"
done
