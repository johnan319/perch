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

mkdir -p "$DIST"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/livedoc-dmg.XXXXXX")"
MOUNT="$(mktemp -d "${TMPDIR:-/tmp}/livedoc-mount.XXXXXX")"
cleanup() {
  hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
  rm -rf "$STAGE" "$MOUNT"
}
trap cleanup EXIT

ditto "$APP" "$STAGE/LiveDoc.app"
ln -s /Applications "$STAGE/Applications"
cp LICENSE "$STAGE/LICENSE.txt"
cp README.md "$STAGE/README.md"

echo "Creating $OUT"
hdiutil create -volname "LiveDoc $VERSION" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$OUT" >/dev/null

# Verify the image actually mounts and carries both the app and the /Applications drag target.
hdiutil attach "$OUT" -nobrowse -readonly -mountpoint "$MOUNT" >/dev/null
test -d "$MOUNT/LiveDoc.app"
test -x "$MOUNT/LiveDoc.app/Contents/MacOS/LiveDoc"
test "$(readlink "$MOUNT/Applications")" = "/Applications"
codesign --verify --deep --strict "$MOUNT/LiveDoc.app"
hdiutil detach "$MOUNT" >/dev/null
rmdir "$MOUNT"

(cd "$DIST" && shasum -a 256 "LiveDoc-$VERSION.dmg" > "LiveDoc-$VERSION.dmg.sha256")
echo "Created $OUT"
echo "Created $DIST/LiveDoc-$VERSION.dmg.sha256"
