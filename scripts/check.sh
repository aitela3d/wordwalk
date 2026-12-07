#!/bin/bash
# All checks that must pass before every commit (CLAUDE.md rule 5):
# build with no warnings in our code, unit tests, swift format lint, content validator.
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCES=(Wordwalk WordwalkKit WordwalkKitTests WordwalkUITests scripts/mascot)
LOG_DIR=build/logs
mkdir -p "$LOG_DIR"

echo "==> XcodeGen"
xcodegen generate --quiet

echo "==> swift format lint"
xcrun swift-format lint --strict --recursive --parallel "${SOURCES[@]}"

echo "==> Content validator"
python3 -I scripts/validate_content.py

echo "==> String Catalog"
python3 -I scripts/check_strings.py | grep -v '^note:' || true
python3 -I scripts/check_strings.py > /dev/null

echo "==> Build and unit tests"
if ! xcodebuild -project Wordwalk.xcodeproj -scheme Wordwalk -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData.noindex -allowProvisioningUpdates \
    test > "$LOG_DIR/test.log" 2>&1; then
    grep -E "error:|failed|FAILED|✘" "$LOG_DIR/test.log" | head -40 || true
    echo "Build or tests FAILED. Full log: $LOG_DIR/test.log"
    exit 1
fi
grep -E "Test run with|Executed .* tests" "$LOG_DIR/test.log" | tail -2 || true

echo "==> Warnings in our code"
ROOT="$(pwd)"
WARNINGS=$(grep -E "^${ROOT}/(Wordwalk|WordwalkKit|WordwalkKitTests|WordwalkUITests|content)/.*warning:" \
    "$LOG_DIR/test.log" | sort -u || true)
if [ -n "$WARNINGS" ]; then
    echo "$WARNINGS"
    echo "Warnings found in our code."
    exit 1
fi

echo "All checks passed."
