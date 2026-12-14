#!/bin/bash
# Switch the app icon: bash tools/set_icon.sh crisp   (or: star, hat)
set -e
cd "$(dirname "$0")/.."
python3 tools/make_icon.py "${1:-crisp}" /tmp/jesterec-icon.png 1024
ROOT=jesterec/Assets.xcassets/AppIcon.appiconset
for s in 16 32 128 256 512; do
  sips -z $s $s /tmp/jesterec-icon.png --out "$ROOT/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) /tmp/jesterec-icon.png --out "$ROOT/icon_${s}x${s}@2x.png" >/dev/null
done
echo "icon set to ${1:-crisp}. Rebuild in Xcode (⌘R)."
