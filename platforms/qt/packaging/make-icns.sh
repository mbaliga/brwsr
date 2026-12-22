#!/bin/sh
# icon-512.png -> brwsr.icns, with the tools every Mac has.
set -e
d=$(mktemp -d)/brwsr.iconset
mkdir -p "$d"
for s in 16 32 128 256; do
  sips -z $s $s "$1" --out "$d/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$1" --out "$d/icon_${s}x${s}@2x.png" >/dev/null
done
cp "$1" "$d/icon_512x512.png"
iconutil -c icns "$d" -o "$2"
