#!/bin/bash
# Renders tool/icon.svg into every existing iOS/Android launcher icon (macOS only). Run from app/.
set -euo pipefail
T=$(mktemp -d)
qlmanage -t -s 1024 -o "$T" tool/icon.svg >/dev/null 2>&1
sips -s format jpeg "$T/icon.svg.png" --out "$T/flat.jpg" >/dev/null   # JPEG drops alpha (App Store needs none)
sips -s format png "$T/flat.jpg" --out "$T/master.png" >/dev/null
for f in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png android/app/src/main/res/mipmap-*/ic_launcher.png; do
  n=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
  sips -z "$n" "$n" "$T/master.png" --out "$f" >/dev/null
done
rm -rf "$T"
