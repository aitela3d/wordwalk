#!/bin/bash
# Builds the phone version from the committed code and publishes it to the "gh-pages" branch (GitHub Pages).
# Usage: scripts/publish_web.sh [--dry-run]
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
DRY=${1:-}

[ -z "$(git status --porcelain)" ] || { echo "Commit everything first."; exit 1; }
VERSION=$(node -p "require('./web/package.json').version")
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "==> Building $VERSION"
mkdir "$WORK/src" "$WORK/pages"
git archive HEAD web content Wordwalk/Resources | tar -x -C "$WORK/src"
(cd "$WORK/src/web" && ln -s "$ROOT/web/node_modules" node_modules && npm run build --silent > "$WORK/build.log" 2>&1) || { tail -30 "$WORK/build.log"; exit 1; }
cp -R "$WORK/src/web/dist/." "$WORK/pages/"
touch "$WORK/pages/.nojekyll"

echo "==> Checking that nothing personal and no keys leave"
BAD="(gh[pousr]_[A-Za-z0-9]{20}|github_pat_[A-Za-z0-9_]{30}|sk-or-v1-[a-f0-9]{20}|BEGIN [A-Z ]*PRIVATE KEY|/Users""/|$(id -un))"
if grep -rnoaIEi "$BAD" "$WORK/pages" | head -5 | grep .; then echo "Stopped: personal data or a key found."; exit 1; fi
du -sh "$WORK/pages" | cut -f1
if [ "$DRY" = --dry-run ]; then (cd "$WORK/pages" && find . -type f | sort | head -40); exit 0; fi

echo "==> Publishing"
URL=$(git remote get-url origin)
# The identity of the public branch: no real name in the public repository.
NAME=$(git log -1 --format=%an public)
EMAIL=$(git log -1 --format=%ae public)
git clone -q --depth 1 --branch gh-pages "$URL" "$WORK/old" 2> /dev/null || git init -q -b gh-pages "$WORK/old"
mv "$WORK/old/.git" "$WORK/pages/.git"
cd "$WORK/pages"
git add -A
if git diff --cached --quiet; then echo "Nothing new."; exit 0; fi
git -c user.name="$NAME" -c user.email="$EMAIL" commit -qm "Wordwalk $VERSION for the phone"
git push -q "$URL" gh-pages
echo "Published: https://aitela3d.github.io/wordwalk/ (GitHub needs a minute)"
