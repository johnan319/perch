<p align="center"><img src="Resources/AppIcon-preview.png" width="128" height="128" alt="Perch app icon"></p>

# Perch

A **Dynamic Island for your MacBook notch**. Perch turns the notch into a live surface for what’s happening now — music, your next calendar event, a focus timer, battery changes and quick capture. The Markdown checklist is one activity, not the whole app.

![Perch expanded](docs/screenshots/perch/expanded.png)

## Download

[**Download the latest DMG →**](https://github.com/johnan319/perch/releases/latest) · macOS 15+ · Universal (Apple silicon + Intel)

1. Open the DMG and drag **Perch** to **Applications**.
2. Launch it. The build is ad hoc-signed and not notarized, so macOS may block the first launch. Right-click **Perch.app → Open**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Perch.app
   ```

3. Choose a Markdown file, or keep the demo document. Everything stays on your Mac.

## What it does

- **Now Playing** — compact artwork and progress in the notch, then artwork, progress and controls on hover. Optional Lock Screen card.
- **Next calendar event** — a live countdown chip, with a detail page and Open Calendar.
- **Focus timer** — configurable session length (Settings → Focus timer), pause/break/completion card; survives sleep and relaunch.
- **Battery / charging** — a short transient when power changes.
- **Today checklist** — read and edit your own Markdown file directly. Tick, add, delete, undo, and quick-capture from anywhere.
- **Space-aware** — the island follows you across desktops, Spaces and full-screen apps.
- **In-app updates** — checks GitHub Releases on launch and every 6 hours; downloads, verifies SHA-256, installs and relaunches inside the app.
- No account, database or telemetry.

## Quick start from source

Requires macOS 15+ and Xcode / Swift.

```sh
./scripts/build-app.sh
./scripts/run-dev.sh
```

Run tests with `swift test`. The app icon and the designed DMG background come from editable SVGs: build them with `rsvg-convert` (`brew install librsvg`) via `./scripts/build-icon.sh` and `./scripts/build-dmg.sh`. Building the DMG also needs `python3 -m pip install dmgbuild`.

## Good to know

- Calendar access is read-only and only requested after you click **Connect Calendar…**.
- Now Playing uses the bundled MIT-licensed MediaRemoteAdapter helper; it is a private-API workaround.
- Lock Screen music is opt-in and uses a private SkyLight window space. It may break after a macOS update.
- The app is not notarized yet — see the download steps above.

## Docs

Feature notes: [docs/FEATURES.md](docs/FEATURES.md) · Decisions: [docs/DECISIONS.md](docs/DECISIONS.md) · Testing: [docs/TESTING.md](docs/TESTING.md) · Roadmap/research: [docs/PLAN.md](docs/PLAN.md) · Releasing: [docs/RELEASING.md](docs/RELEASING.md)

## License

[MIT](LICENSE). The bundled MediaRemoteAdapter keeps its own license in [`Resources/MediaRemoteAdapter-LICENSE.txt`](Resources/MediaRemoteAdapter-LICENSE.txt).
