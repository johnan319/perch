<p align="center"><img src="Resources/AppIcon-source.png" width="128" height="128" alt="LiveDoc app icon"></p>

# LiveDoc

**A dynamic-island-style living document for the MacBook notch.**  
Working prototype — SwiftUI + AppKit, macOS 15+, one plain Markdown file.

## Download

[**Download the latest LiveDoc DMG →**](https://github.com/johnan319/livedoc/releases/latest) · Universal (Apple silicon + Intel) · macOS 15+

1. Open the DMG and drag **LiveDoc** to **Applications**.
2. Launch it. This build is signed ad hoc and not notarized yet, so macOS may block the first launch. Right-click **LiveDoc.app → Open**, or clear the quarantine flag:

   ```sh
   xattr -dr com.apple.quarantine /Applications/LiveDoc.app
   ```

Only download builds from this repository's Releases page. The source is [MIT licensed](LICENSE); reproducible builds live behind [`scripts/build-dmg.sh`](scripts/build-dmg.sh).

Releasing steps are in [docs/RELEASING.md](docs/RELEASING.md).

![LiveDoc expanded](docs/screenshots/expanded.png)

[compact](docs/screenshots/compact.png) · [expanded](docs/screenshots/expanded.png) · [now playing](docs/screenshots/nowplaying.png) · [lock screen music](docs/screenshots/lock-screen-nowplaying.png) · [Today + Now Playing chip](docs/screenshots/today-nowplaying-chip.png) · [next event](docs/screenshots/calendar-event.png) · [Today + calendar chip](docs/screenshots/today-calendar-chip.png) · [focus complete](docs/screenshots/transient.png) · [charging](docs/screenshots/battery-charging.png) · [on battery](docs/screenshots/battery-unplugged.png) · [welcome](docs/screenshots/welcome.png) · [settings](docs/screenshots/settings.png) · [file changed on disk](docs/screenshots/conflict.png)

## What it is

Hover the notch: the black shape grows into a small page showing the tasks in your Markdown file. Tick a task, add a line, start a 25:00 focus timer — without switching apps. Move away and it collapses back into the notch (or into the compact progress-and-countdown bar while the timer runs). When the timer ends, a short completion card offers a break.

The Markdown file is the only source of truth. No database, no account, no telemetry.

## Run it

Requirements: macOS 15+ (built and tested on macOS 27.3), Xcode 27 / Swift 6.4.

```sh
./scripts/build-app.sh
./scripts/run-dev.sh
```

`run-dev.sh` sets `LIVEDOC_DATA_DIR` to the repo's `LiveDocData/` folder, so the document is easy to find and edit: `LiveDocData/Today.md`. A normal launch (double-clicking `build/LiveDoc.app`) uses the last document path stored in UserDefaults (currently the same file), and a fresh install defaults to `~/Documents/LiveDoc/Today.md`.

A fresh non-dev install opens a welcome window first: keep the demo checklist or choose another Markdown file. Document, shortcut and login settings are then one click away behind the gear in the Today footer (or the menu-bar **Settings…** item).

In this managed/sandboxed environment, the SwiftPM sandbox cannot start, so build with:

```sh
TMPDIR=$PWD/.build/tmp CLANG_MODULE_CACHE_PATH=$PWD/.build/clang-module-cache \
  ./scripts/build-app.sh --disable-sandbox
```

Tests:

```sh
swift test --disable-sandbox
```

Preview the Now Playing page without real playback (env-gated fixture):

```sh
LIVEDOC_FAKE_NOWPLAYING=1 LIVEDOC_FAKE_ARTWORK=$PWD/docs/sample-artwork.png ./scripts/run-dev.sh
```

Now Playing reads through the bundled MediaRemoteAdapter helper (MIT; licence in `Resources/`), because macOS 15.4+ blocks direct MediaRemote metadata.

Screenshot/debug seams: `LIVEDOC_FORCE_ONBOARDING=1` (welcome), `LIVEDOC_SHOW_SETTINGS=1` (Settings), `LIVEDOC_STATE=expanded LIVEDOC_CONFLICT=1` (conflict banner, auto-dismisses after 6 s), `LIVEDOC_FAKE_CALENDAR=1|page` (sample event / open its page), `LIVEDOC_FAKE_BATTERY=plugged|unplugged` (battery transient) and `LIVEDOC_FAKE_LOCKED=1` (Lock Screen preview without actually locking).

**Calendar permission tip:** the first EventKit request only prompts when macOS sees LiveDoc as a real GUI app. If you start the binary with `run-dev.sh`, use `open -n build/LiveDoc.app` for the Connect Calendar test; a direct exec returns `granted = false` and the Settings row now explains this.

## What is implemented in v0.0.2

- **Notch geometry from AppKit** — reads `NSScreen.safeAreaInsets` and the auxiliary top areas at runtime. On this Mac: **220 × 38 pt** notch in a 1800 × 1169 pt screen at 2×. A top-centre floating pill is the fallback on displays without a notch.
- **Three island states**
  - `dormant` — exactly the notch silhouette;
  - `compact` — notch width + 156 pt: ring, `3/7`, countdown (`376 × 38 pt`);
  - `expanded` — Today page `520 × 326 pt`; Now Playing and Next Event `520 × 248 pt`; the timer-complete/battery card uses a shorter `520 × 180 pt` shape.

  A first pass was 660 × 428 pt. After comparing BoringNotch's opened page (640 × 190 pt, `boringNotch/sizing/matters.swift`) and the Notchable / NotchPad screenshots, that felt like a modal window rather than an island: I cut the page by ~42%, reduced body text to 14–15 pt and row height to 30 pt. The latest pass fixed the gutter properly: the notch silhouette tapers **20 pt inward at mid-height**, so the 24 pt visible gutter needs **44 pt from the bounding box** (20 taper + 24 padding). It was 24 pt from the box = only ~4 pt visible before. Compact uses 22 pt from its box = 12 pt visible.
- **Native macOS look, Liquid Glass** — system SF typography (no rounded display face), the user's system accent colour, secondary-label hierarchy, hover row highlight, hidden separators, native push/glass button styles. On macOS 26+ the primary/secondary buttons use `.glassProminent` / `.glass`, the Now Playing chip, add field and transport controls use `.glassEffect` inside a `GlassEffectContainer`, with a quiet flat fallback on macOS 15. Everything is gated in `GlassSupport.swift`. No glass-on-glass.
- **Now Playing** — the second activity. A compact waveform (with the progress ring) appears while music plays. Hover opens the Now Playing page: album art, title / artist / album / source, elapsed/duration progress, and translucent back / play-pause / forward controls. A **Now Playing** chip in the Today header switches to the player; **Today** switches back. Starting playback switches the page automatically; stopping resets to Today. Reading uses the bundled **MediaRemoteAdapter** helper because macOS 15.4+ blocks direct MediaRemote metadata; controls use the adapter's `send` command. Polls once every 1.5 s on a utility queue. Transport buttons follow `supportedCommands` from the adapter, so an unavailable action is disabled (for example Forward on a one-track library).
- **Lock Screen Now Playing (opt-in)** — Settings → Lock Screen → **Now Playing on the Lock Screen**. While the display is locked and a media session exists, a 500 × 136 glass card floats above the bottom-centre of the main display: artwork, title/artist/album, progress, elapsed/duration, and the same back/play-pause/forward controls (unavailable commands disabled). It hides on unlock and does not intercept lock-screen input. Built in SkyLight by creating an absolute-level window space (private API; not App-Store safe, may break on macOS updates); it uses the same MediaRemoteAdapter source as the notch player. Real lock/unlock has not been exercised here — only the `LIVEDOC_FAKE_LOCKED=1` preview, so this needs a physical lock-screen smoke test. The ordinary notch hover monitor is disabled while locked and the island is collapsed when locking.
- **Next calendar event** — a read-only EventKit source, connected explicitly from Settings (no permission prompt on launch). After full access, the soonest event that is still running or starts within 24 h shows as a glass chip in the Today header (`Next · 2:30 pm`, `Tomorrow · …`, or `Now`). Clicking it opens the `520 × 248` **NEXT EVENT** page: title, day/time range, live countdown, location, calendar name, and Open Calendar. Events refresh on EventKit changes, every 30 s, and when the app becomes active. All-day events are included; nothing is written to Calendar.
- **Battery / charging transient** — IOKit's power-source notification fires only when AC is connected or removed: a 6 s card shows `Charging · 33% · 42 min to full`, `On battery · 33% · 1 hr 9 min remaining`, or the plugged/not-charging state, with a level-appropriate battery symbol. It sits in the same transient lane as the timer-complete card (not a persistent battery widget).
- **Hover is immediate** — one mouse-move event inside expands on that same event; exiting the shape collapses on the next event when not pinned, editing or transient. The old 120 ms enter and 300 ms leave intent timers are gone. Clicking inside a hover-opened island no longer pins it, so it still collapses on unhover after ticking a task or finishing an edit. Pin explicitly by clicking the collapsed notch or menu **Open LiveDoc**; Esc or click-outside retracts.
- **One Space at a time** — the panel no longer joins all Spaces. Swiping left/right to another desktop leaves the island behind (including hover), and returning to its Space brings it back. An explicit **Quick capture** or menu **Open LiveDoc** from another Space rebuilds the panel on the active Space; it never switches the user's Space. Closed/minimized state is per-Space just like a normal window.
- **Checklist** — tick from a real button click; writes only the bracket character at that line (`[ ]` → `[x]`), preserving the rest of the file. Text is editable by clicking it; `+ Add a line…` adds a checklist item. Hovering a row reveals a small **trash** button at the right (also **right-click → Delete Task**); it removes exactly that source line and can be undone. A file + directory watcher reloads external edits (including atomic editor saves).
- **Undo, redo & file-conflict safety** — task toggles, edits, adds and deletes are undoable via the footer undo/redo arrows and ⌘Z / ⇧⌘Z (the hidden Edit menu also names the action). History is in-memory for the current document session. An external reload clears it; a write attempted after an unseen external change is refused, the disk state is reloaded and a 6 s banner asks you to retry instead of clobbering the other editor.
- **Focus timer** — 25:00, bound to the active task, pause/resume/stop; survives sleep, quit and relaunch by storing an absolute deadline. On completion, the island expands to a short completion card with **Start 5:00 break** and **Done**; it auto-dismisses after 8 s.
- **Quick capture anywhere** — global `⌃⌥Space` hotkey by default (Carbon; no Accessibility permission), with `⌥⌘Space` and `⌃⌘Space` presets in Settings. Opens the island and focuses the add field. Enter adds and (for hotkey capture) collapses again.
- **Settings & first run** — a native Settings window (460 × 850 content) behind the Today footer gear or menu-bar **Settings…** covers the document (Choose / Reveal / Open), the quick-capture shortcut, **Calendar** (Connect / Open Settings / current event), **Lock Screen**, and **Open at login** (`SMAppService`). The first-run welcome lets you keep the demo document or choose a Markdown file.
- **Today header polish** — an uppercase **TODAY** module eyebrow now matches the Now Playing header, the Now Playing chip is quieter, Focus is a secondary glass control with an accent label, and inline undo/redo arrows appear only when there is history to use.
- **Menu-bar item** — Open LiveDoc, Quick capture, Settings…, Choose document…, Create demo document, Open document, Reveal in Finder, Quit.
- **Focus hand-back** — after the island has made this accessory app active (e.g. to type in a field), collapsing reactivates the previously active app.
- **Motion system** — one animated `IslandShape`, spring timings from `Motion`, content fades on the same beat as the shape (no delayed second act), shadow only after the shape settles, Reduce Motion switches to a short fade. See `Sources/LiveDoc/Types.swift` and `IslandView.swift`.
- **Accessibility** — every control appears in the AX tree (buttons, text fields, labels); full keyboard flow through the panel; hidden Edit menu so ⌘C/⌘V/⌘A work in fields.

### Not yet built

Per-task due dates · daily rollover · URL live fields · macOS 27.3 ActivityKit Live Activity · iOS app · notarized distribution / Sparkle. Also still unmeasured: 120 Hz frame pacing, multi-display and sleep/wake behaviour. The plan for these is in [docs/PLAN.md](docs/PLAN.md) and [docs/FEATURES.md](docs/FEATURES.md).

**Now Playing verification:** the page was first built with the env-gated fixture, then tested against real **Apple Music** playback on macOS 27.3 (a local 90.95 s WAV, *Assignment*): title, source, duration and elapsed time matched; pause → resume worked from the island; Previous restarted the track; playback also launched the Now Playing page and its end returned to Today. Spotify with real artwork has not yet been exercised. MediaRemoteAdapter remains a private-API workaround via `/usr/bin/perl` (not App-Store friendly) and can change between macOS releases.

## Architecture (short)

```
Sources/LiveDoc/
  main.swift             app entry (NSApp, accessory)
  AppDelegate.swift      status item, menu, document actions, debug states
  AppModel.swift         state machine, editing, timer orchestration
  IslandController.swift NSPanel, hover keyboard policy, global/local mouse monitors
  IslandView.swift       all SwiftUI content for compact / Today / Now Playing / transient
  NowPlayingModel.swift  MediaRemoteAdapter polling, JSON decode, transport controls
  LockScreenController.swift  opt-in SkyLight lock-screen space + Now Playing glass card
  CalendarModel.swift    EventKit next-event source, 24 h selection, formatting
  BatteryMonitor.swift   IOKit power-source monitor + battery transient copy
  AppSettings.swift      hotkey preset + SMAppService login item
  SettingsView.swift     Settings window, welcome view, companion NSWindow
  GlassSupport.swift     Liquid Glass modifiers with macOS 15 fallback
  IslandShape.swift      animatable notch ↔ island path
  Types.swift            notch metrics, layouts, Motion tokens, Palette
  DocumentStore.swift    Markdown checklist store, minimal source-range writes, watcher
  FocusTimer.swift       persistent absolute-deadline timer
  GlobalHotKey.swift     Carbon ⌃⌥Space registration
  DebugLog.swift         opt-in file logging via LIVEDOC_LOG
Tests/LiveDocTests/      parser, store, undo/conflict/delete, shape, Now Playing, calendar, battery tests (24, all passing)
```

### The motion contract as built

| Interaction | Implementation |
|---|---|
| open | `.snappy(duration: 0.40, extraBounce: 0.08)` via `withAnimation` |
| close | `.smooth(duration: 0.30)`, no bounce |
| hover | no timer: enters and leaves on the next mouse-move event |
| Spaces | belongs to one Space (`.managed`, not `.canJoinAllSpaces`); popup-open re-homes on explicit action only |
| content reveal | opacity fade starts with the shape (0.20 s in, 0.12 s out) |
| check / numeric changes | `.numericText()` transitions + short snappy tick spring |
| shadow | fades in 340 ms after expansion begins; gone immediately on collapse |
| one clock | the panel is fixed at 600 × 400 pt and never resizes; only the SwiftUI shape animates. When collapsed the window ignores mouse events — its transparent area cannot block the menu bar. |
| keyboard focus | `.nonactivatingPanel`, `canBecomeKey` gated by state; `makeKey()` only for editing; always resigns on collapse |
| reduce motion | model animations switch to `Motion.reduced` (0.12 s fade) |

## Verification notes (macOS 27.3, 2026-12-16)

- 24 unit tests pass (`swift test --disable-sandbox`). Deletion coverage: removing a task line leaves the rest of the document byte-identical and Undo restores the line.
- Manual: hover expand → real CGEvent click on a checkbox writes the file and updates the count → Esc collapses; start timer → pointer leaves → compact timer countdown keeps ticking → timer ends → short completion card with both glass buttons; hotkey opens focused add field, typing + Return appends the task and collapses; external `echo >> Today.md` appears live in the island; quitting and relaunching restores a running timer.
- Settings/undo manual: gear opens the native Settings window at 460 × 640 with all sections visible; switching the shortcut to `⌥⌘Space` re-registered Carbon and quick capture worked; the undo arrow and Edit ▸ Undo Add Task both restored the task; inline undo → redo restored the checkbox twice; the welcome screen was forced, **Use the Demo Document** closed it and set the onboarding flag; **Open at login** registered through SMAppService and was toggled back off; the conflict header was shown and auto-dismissed after 6 s.
- Real Now Playing: started *Assignment* from Apple Music (local WAV, 90.95 s). LiveDoc switched to the Now Playing page, showed Assignment / Music / 1:31 and a ticking time, disabled Forward because the adapter lists NextTrack as unavailable, paused and resumed playback from the island, Previous restarted the track (adapter reported elapsed ≈ 1.5 s), and the end of the track returned the page to Today. The env-gated fixture (`LIVEDOC_FAKE_NOWPLAYING=1`) remains the way to review artwork.
- Calendar/battery manual: event chip + Next Event page verified with `LIVEDOC_FAKE_CALENDAR` (Design review, Studio 2, Work); after launching through `open -n build/LiveDoc.app`, clicking **Connect Calendar…** led to `Connected — showing your next event` and a real all-day calendar entry loaded with its location and calendar name (details not reproduced in the repo). `Open Calendar` is wired to the Calendar app. Battery transients verified in both `plugged` and `unplugged` previews from IOKit's real 33% snapshot; a physical cable reconnect was not performed. The timer-complete transient was re-verified after the padding change, including auto-dismiss. Padding measured on the screenshot: expanded visible gutter 24 pt (44 pt box inset), compact 12 pt (22 pt box inset).
- Hover measurement from `LIVEDOC_LOG`: timer removed — `hover enter -> expand` → `presentation dormant -> expanded` delta 0.18 ms; `hover leave -> collapse` → `presentation expanded -> dormant` delta 0.34 ms. (Before: fixed 120 ms and 300 ms waits plus the animation.) The content fade delay was also removed so shape and copy finish together, not in two stages.
- Hover interaction check: hover in → click inside → move out collapses (click no longer pins); explicit pin from the menu still holds. Editing holds the island while `editingField` is set; if the pointer is already outside when editing ends, it collapses right away.
- Motion review: slowed the main spring roughly 25% — open 0.32 → 0.40 s, close 0.24 → 0.30 s; content 0.16 → 0.20 s in / 0.10 → 0.12 s out, page crossfade 0.16 → 0.18 s, shadow starts at 340 ms instead of 280. Hover still fires with no timer.
- Space check (using SkyLight to set the active Space because synthetic Ctrl-Right was not delivered): Space 5 → 1 made the island disappear; 1 → 5 brought the same dormant window back. Hovering the notch on Space 1 did nothing. Quick capture on Space 1 logged `rebuild panel on active Space` and showed the island there; after re-homing, Space 5 had no island until the hotkey re-homed it back. Settled on Space 5.
- Music waveform blink fix: the compact waveform no longer uses `.symbolEffect(.variableColor, .repeating)`; it restarted on every 1.5 s Now Playing publish and read as a few blinks. The indicator is now a steady accent waveform while music is playing.
- MediaRemoteAdapter's own `test` command returns 0; direct MediaRemote probing was blocked before macOS 15.4, which the adapter works around.
- Screenshots in `docs/screenshots/` were captured from the running app through Computer Use (window screenshots are transparent, composited on white).
- Product plan / research / sources: [docs/PLAN.md](docs/PLAN.md) · [docs/DECISIONS.md](docs/DECISIONS.md)
- The rest of the island (music, calendar, battery, design rules): [docs/FEATURES.md](docs/FEATURES.md)
- Reference notes (MacNotch, Droppy comparison): [docs/REFERENCES.md](docs/REFERENCES.md)

## Contributing

Issues and pull requests are welcome. Build and test locally with `./scripts/build-dmg.sh` and `swift test`; the app requires macOS 15+ (built and tested on macOS 27.3). The app icon's editable source is `Resources/AppIcon.svg`; run `./scripts/build-icon.sh` after changing it.

## License

LiveDoc is released under the [MIT License](LICENSE). The bundled MediaRemoteAdapter helper keeps its own MIT license in [`Resources/MediaRemoteAdapter-LICENSE.txt`](Resources/MediaRemoteAdapter-LICENSE.txt).
