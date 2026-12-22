#!/bin/bash
# Phone copies of Biscuit and of the app icon, made from the Mac app's own images (pics/ is never touched).
# Needs cwebp (`brew install webp`); the results are committed, so a normal build does not run this.
set -euo pipefail
cd "$(dirname "$0")/../.."
ASSETS=Wordwalk/Resources/Assets.xcassets
mkdir -p web/public/biscuit
for file in "$ASSETS"/Mascot/*/biscuit-*.png; do
    mood=$(basename "$file" .png)
    cwebp -quiet -q 84 -alpha_q 90 -resize 0 720 "$file" -o "web/public/biscuit/${mood#biscuit-}.webp"
done
ICON=$(mktemp -d)/icon.png
swift web/scripts/icon.swift "$ASSETS/Mascot/biscuit-neutral.imageset/biscuit-neutral.png" "$ICON"
for pair in 180:apple-touch-icon 192:icon-192 512:icon-512; do
    sips -z "${pair%%:*}" "${pair%%:*}" "$ICON" --out "web/public/${pair##*:}.png" > /dev/null
done
