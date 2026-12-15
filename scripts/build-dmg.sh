#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
APP="$ROOT/build/LiveDoc.app"
DIST="$ROOT/dist"
OUT="$DIST/LiveDoc-$VERSION.dmg"

# Build a universal app by default. Extra arguments are forwarded to build-app.sh
# (for example --disable-sandbox in a restricted CI environment).
if [[ "${1:-}" == "--skip-build" ]]; then
  shift
else
  ./scripts/build-app.sh --arch arm64 --arch x86_64 "$@"
fi

if [[ ! -d "$APP" ]]; then
  echo "Missing $APP — build the app first." >&2
  exit 1
fi

ARCHS="$(lipo -archs "$APP/Contents/MacOS/LiveDoc")"
echo "LiveDoc $VERSION ($ARCHS)"
if [[ "$ARCHS" != *arm64* || "$ARCHS" != *x86_64* ]]; then
  echo "warning: expected a universal (arm64 + x86_64) app; got: $ARCHS" >&2
fi

# The styled Finder window needs dmgbuild. Prefer an explicit binary, then the
# ignored local virtualenv used by this repo, then a system install.
DMGBUILD="${DMGBUILD_BIN:-}"
if [[ -z "$DMGBUILD" && -x "$ROOT/.build/dmgbuild-venv/bin/dmgbuild" ]]; then DMGBUILD="$ROOT/.build/dmgbuild-venv/bin/dmgbuild"; fi
if [[ -z "$DMGBUILD" ]] && command -v dmgbuild >/dev/null 2>&1; then DMGBUILD="$(command -v dmgbuild)"; fi
if [[ -z "$DMGBUILD" ]]; then
  echo "dmgbuild is required: python3 -m pip install dmgbuild" >&2
  exit 1
fi
if ! command -v rsvg-convert >/dev/null 2>&1; then
  echo "rsvg-convert is required: brew install librsvg" >&2
  exit 1
fi

mkdir -p "$DIST"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/livedoc-dmg.XXXXXX")"
MOUNT="$(mktemp -d "${TMPDIR:-/tmp}/livedoc-mount.XXXXXX")"
cleanup() {
  hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
  rm -rf "$WORK" "$MOUNT"
}
trap cleanup EXIT

# Substitute the version into the committed SVG, then rasterize 1x + Retina
# backgrounds; dmgbuild combines them into a HiDPI Finder background.
sed "s/__VERSION__/$VERSION/g" Resources/dmg-background.svg > "$WORK/background.svg"
rsvg-convert -w 640 -h 420 "$WORK/background.svg" -o "$WORK/background.png"
rsvg-convert -w 1280 -h 840 "$WORK/background.svg" -o "$WORK/background@2x.png"

export LIVEDOC_DMG_ROOT="$ROOT"
export LIVEDOC_DMG_APP="$APP"
export LIVEDOC_DMG_BACKGROUND="$WORK/background.png"
export LIVEDOC_DMG_ICON="$ROOT/Resources/AppIcon.icns"

echo "Creating $OUT"
rm -f "$OUT"
"$DMGBUILD" -s "$ROOT/scripts/dmg-settings.py" "LiveDoc $VERSION" "$OUT"

# Verify the image mounts, keeps the drag target, carries the background and a real signed app.
hdiutil attach "$OUT" -nobrowse -readonly -mountpoint "$MOUNT" >/dev/null
test -d "$MOUNT/LiveDoc.app"
test -x "$MOUNT/LiveDoc.app/Contents/MacOS/LiveDoc"
test "$(readlink "$MOUNT/Applications")" = "/Applications"
test -f "$MOUNT/.background.tiff" -o -f "$MOUNT/.background.png"
test -f "$MOUNT/.VolumeIcon.icns"
codesign --verify --deep --strict "$MOUNT/LiveDoc.app"
hdiutil detach "$MOUNT" >/dev/null
rmdir "$MOUNT"

(cd "$DIST" && shasum -a 256 "LiveDoc-$VERSION.dmg" > "LiveDoc-$VERSION.dmg.sha256")
echo "Created $OUT"
echo "Created $DIST/LiveDoc-$VERSION.dmg.sha256"
