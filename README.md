<p align="center"><img src="Resources/AppIcon-source.png" width="128" height="128" alt="LiveDoc app icon"></p>

# LiveDoc

A living Markdown checklist for your MacBook notch. Hover the notch to plan, tick things off, run a focus timer, see what’s playing, or check the next calendar event.

![LiveDoc expanded](docs/screenshots/expanded.png)

## Download

[**Download the latest DMG →**](https://github.com/johnan319/livedoc/releases/latest) · macOS 15+ · Universal (Apple silicon + Intel)

1. Open the DMG and drag **LiveDoc** to **Applications**.
2. Launch it. The build is ad hoc-signed and not notarized, so macOS may block the first launch. Right-click **LiveDoc.app → Open**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/LiveDoc.app
   ```

3. Choose a Markdown file, or keep the demo document. Everything stays on your Mac.

## What it does

- Reads and edits a plain Markdown checklist in the notch.
- Tick, edit, add, delete and undo tasks without leaving your current app.
- Shows Now Playing, the next calendar event and battery changes.
- Has a 25-minute focus timer and a global quick-capture shortcut.
- Can show Now Playing on the Lock Screen (opt-in).
- Stays on its current Space when you swipe desktops.
- Has no account, database or telemetry.

## Quick start from source

Requires macOS 15+ and Xcode / Swift.

```sh
./scripts/build-app.sh
./scripts/run-dev.sh
```

Run tests with `swift test`. Build the icon with `./scripts/build-icon.sh`, or make a release DMG with `./scripts/build-dmg.sh`.

## Good to know

- Calendar access is read-only and only requested after you click **Connect Calendar…**.
- Now Playing uses the bundled MIT-licensed MediaRemoteAdapter helper; it is a private-API workaround.
- Lock Screen music is opt-in and uses a private SkyLight window space. It may break after a macOS update.
- The app is not notarized yet — see the download steps above.

## Docs

Feature notes: [docs/FEATURES.md](docs/FEATURES.md) · Decisions: [docs/DECISIONS.md](docs/DECISIONS.md) · Roadmap/research: [docs/PLAN.md](docs/PLAN.md) · Releasing: [docs/RELEASING.md](docs/RELEASING.md)

## License

[MIT](LICENSE). The bundled MediaRemoteAdapter keeps its own license in [`Resources/MediaRemoteAdapter-LICENSE.txt`](Resources/MediaRemoteAdapter-LICENSE.txt).
