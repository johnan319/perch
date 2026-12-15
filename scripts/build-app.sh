#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release "$@"

APP="$ROOT/build/LiveDoc.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/LiveDoc" "$APP/Contents/MacOS/LiveDoc"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"; fi
if [ -d "Resources/MediaRemoteAdapter.framework" ]; then ditto "Resources/MediaRemoteAdapter.framework" "$APP/Contents/Resources/MediaRemoteAdapter.framework"; fi
if [ -f "Resources/mediaremote-adapter.pl" ]; then cp "Resources/mediaremote-adapter.pl" "$APP/Contents/Resources/mediaremote-adapter.pl"; fi
if [ -f "Resources/MediaRemoteAdapter-LICENSE.txt" ]; then cp "Resources/MediaRemoteAdapter-LICENSE.txt" "$APP/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"; fi
if [ -f "LICENSE" ]; then cp "LICENSE" "$APP/Contents/Resources/LICENSE.txt"; fi
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "built $APP"
echo "run: open \"$APP\""
