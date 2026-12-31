#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SVG="Resources/AppIcon.svg"
SOURCE="Resources/AppIcon-preview.png"
ICNS="Resources/AppIcon.icns"

if command -v rsvg-convert >/dev/null 2>&1; then
  rsvg-convert -w 1024 -h 1024 "$SVG" -o "$SOURCE"
else
  echo "rsvg-convert not found — using the checked-in 1024 px AppIcon-preview.png (install librsvg to rasterize AppIcon.svg)." >&2
fi

ICONSET="$(mktemp -d "${TMPDIR:-/tmp}/perch-icon.XXXXXX")/AppIcon.iconset"
mkdir -p "$ICONSET"

emit() {
  local pixels="$1" name="$2"
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w "$pixels" -h "$pixels" "$SVG" -o "$ICONSET/$name"
  else
    sips -z "$pixels" "$pixels" "$SOURCE" --out "$ICONSET/$name" >/dev/null
  fi
}

emit 16 icon_16x16.png
emit 32 icon_16x16@2x.png
emit 32 icon_32x32.png
emit 64 icon_32x32@2x.png
emit 128 icon_128x128.png
emit 256 icon_128x128@2x.png
emit 256 icon_256x256.png
emit 512 icon_256x256@2x.png
emit 512 icon_512x512.png
emit 1024 icon_512x512@2x.png

iconutil -c icns "$ICONSET" -o "$ICNS"
rm -rf "$(dirname "$ICONSET")"
echo "Built $ICNS from $SVG"
