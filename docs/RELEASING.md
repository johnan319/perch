# Releasing LiveDoc

1. Bump `CFBundleShortVersionString` / `CFBundleVersion` in `Resources/Info.plist`. If the icon changed, edit `Resources/AppIcon.svg` and run `./scripts/build-icon.sh`.
2. Run `swift test --disable-sandbox` and `./scripts/build-dmg.sh` (add `--disable-sandbox` when the running environment blocks SwiftPM's sandbox). This produces `dist/LiveDoc-<version>.dmg` and its `.sha256`. The designed DMG requires `rsvg-convert` (`brew install librsvg`) and `dmgbuild` (`python3 -m pip install dmgbuild`), both documented in the README.
3. Commit and tag: `git tag v<version> && git push origin main --tags`.
4. Publish the tag with both files attached: `gh release create v<version> dist/LiveDoc-<version>.dmg dist/LiveDoc-<version>.dmg.sha256 --generate-notes --verify-tag`.

The release build is a universal (`arm64` + `x86_64`) app signed ad hoc. Without an Apple Developer ID and notarization, first launch needs **Right-click → Open** (or clearing `com.apple.quarantine`), as documented in the README.
