#!/bin/bash
# Writes the examples that keep the phone version's study rules equal to the Mac app's (D-051): the Swift code
# computes them, `web/tests/engine.test.ts` checks TypeScript against them. Run it after changing the rules in
# WordwalkKit or the content; `check.sh` fails while the files are out of date.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/logs
xcodegen generate --quiet
if ! TEST_RUNNER_WORDWALK_FIXTURES=1 xcodebuild -project Wordwalk.xcodeproj -scheme Wordwalk -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData.noindex -allowProvisioningUpdates \
    -only-testing:WordwalkKitTests/WebFixtureTests test > build/logs/fixtures.log 2>&1; then
    grep -E "error:|✘" build/logs/fixtures.log | head -20
    exit 1
fi
ls -la web/tests/fixtures
