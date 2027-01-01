#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release "$@"

APP="$ROOT/build/Perch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/Perch" "$APP/Contents/MacOS/Perch"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"; fi
if [ -d "Resources/MediaRemoteAdapter.framework" ]; then ditto "Resources/MediaRemoteAdapter.framework" "$APP/Contents/Resources/MediaRemoteAdapter.framework"; fi
if [ -f "Resources/mediaremote-adapter.pl" ]; then cp "Resources/mediaremote-adapter.pl" "$APP/Contents/Resources/mediaremote-adapter.pl"; fi
if [ -f "Resources/MediaRemoteAdapter-LICENSE.txt" ]; then cp "Resources/MediaRemoteAdapter-LICENSE.txt" "$APP/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"; fi
if [ -f "LICENSE" ]; then cp "LICENSE" "$APP/Contents/Resources/LICENSE.txt"; fi
# Ad-hoc signing normally derives the designated requirement from the binary's cdhash, which
# changes on every build. macOS TCC then treats each update as a different app and drops
# Calendar permission. A stable identifier-based requirement keeps TCC grants across builds.
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' Resources/Info.plist)"
codesign --force --deep --sign - \
  --requirements "=designated => identifier \"$BUNDLE_ID\"" \
  "$APP" >/dev/null 2>&1 || true
echo "built $APP"
echo "run: open \"$APP\""
