# Releasing Perch

1. Bump `CFBundleShortVersionString` / `CFBundleVersion` in `Resources/Info.plist`. If the icon changed, edit `Resources/AppIcon.svg` and run `./scripts/build-icon.sh`.
2. Run `swift test --disable-sandbox` and `./scripts/build-dmg.sh` (add `--disable-sandbox` when the running environment blocks SwiftPM's sandbox). This produces `dist/Perch-<version>.dmg` and its `.sha256`. The designed DMG requires `rsvg-convert` (`brew install librsvg`) and `dmgbuild` (`python3 -m pip install dmgbuild`), both documented in the README.
3. Commit and tag: `git tag v<version> && git push origin main --tags`.
4. Publish the tag with both files attached: `gh release create v<version> dist/Perch-<version>.dmg dist/Perch-<version>.dmg.sha256 --generate-notes --verify-tag`.

Perch's in-app updater polls GitHub's `releases/latest`, downloads the `Perch-*.dmg` asset, verifies the matching `.dmg.sha256`, then replaces and relaunches the installed app. Keep the tag in `v<semver>` form and always upload both assets.

The release build is a universal (`arm64` + `x86_64`) app signed ad hoc. Without an Apple Developer ID and notarization, first launch needs **Right-click → Open** (or clearing `com.apple.quarantine`), as documented in the README.
