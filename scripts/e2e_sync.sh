#!/bin/bash
# Proof that the Mac app and the phone version share progress: the Mac code (as a test) and the built web app
# (in WebKit) exchange answers through a local server that behaves like GitHub. No key, no network.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/logs
PORT=4198
XCODE=(xcodebuild -project Wordwalk.xcodeproj -scheme Wordwalk -configuration Debug
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData.noindex -allowProvisioningUpdates)

# Both sides are built first and at the same time, so that neither waits for the other's compiler later.
xcodegen generate --quiet
WEB=""
if [ -z "${SKIP_WEB_BUILD:-}" ]; then
    (cd web && npm run build --silent > ../build/logs/web-build.log 2>&1) & WEB=$!
fi
"${XCODE[@]}" build-for-testing > build/logs/e2e-build.log 2>&1 || { grep "error:" build/logs/e2e-build.log | sort -u | head -20; exit 1; }
[ -z "$WEB" ] || wait "$WEB" || { tail -20 build/logs/web-build.log; exit 1; }

node web/e2e/hub-server.ts $PORT & HUB=$!
trap 'kill $HUB 2> /dev/null || true' EXIT
(cd web && HUB=http://127.0.0.1:$PORT exec npx playwright test mac --output test-results/mac > ../build/logs/e2e-web.log 2>&1) & WEB=$!
TEST_RUNNER_WORDWALK_HUB=http://127.0.0.1:$PORT "${XCODE[@]}" \
    -only-testing:WordwalkKitTests/SyncEndToEndTests test-without-building > build/logs/e2e-mac.log 2>&1 & MAC=$!
fail() {
    kill "$WEB" "$MAC" 2> /dev/null || true
    grep -E "✘|error:" build/logs/e2e-mac.log | head -20 || true
    tail -40 build/logs/e2e-web.log
    exit 1
}
# If one side fails, the other would only wait for it.
while kill -0 "$WEB" 2> /dev/null && kill -0 "$MAC" 2> /dev/null; do sleep 0.5; done
if kill -0 "$WEB" 2> /dev/null; then wait "$MAC" || fail; else wait "$WEB" || fail; fi
wait "$MAC" || fail
wait "$WEB" || fail
grep -E "Test run with" build/logs/e2e-mac.log | tail -1
tail -1 build/logs/e2e-web.log
./scripts/clean_builds.sh
