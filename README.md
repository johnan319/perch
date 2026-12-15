# LiveDoc

**A dynamic-island-style living document for the MacBook notch.**  
Working prototype — SwiftUI + AppKit, macOS 15+, one plain Markdown file.

![LiveDoc expanded](docs/screenshots/expanded.png)

[compact](docs/screenshots/compact.png) · [expanded](docs/screenshots/expanded.png) · [now playing](docs/screenshots/nowplaying.png) · [Today + Now Playing chip](docs/screenshots/today-nowplaying-chip.png) · [focus complete](docs/screenshots/transient.png)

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

## What is implemented (v0.2)

- **Notch geometry from AppKit** — reads `NSScreen.safeAreaInsets` and the auxiliary top areas at runtime. On this Mac: **220 × 38 pt** notch in a 1800 × 1169 pt screen at 2×. A top-centre floating pill is the fallback on displays without a notch.
- **Three island states**
  - `dormant` — exactly the notch silhouette;
  - `compact` — notch width + 156 pt: ring, `3/7`, countdown (`376 × 38 pt`);
  - `expanded` — Today page `520 × 326 pt`; Now Playing `520 × 248 pt`; the timer-complete card uses a shorter `520 × 180 pt` shape.

  A first pass was 660 × 428 pt. After comparing BoringNotch's opened page (640 × 190 pt, `boringNotch/sizing/matters.swift`) and the Notchable / NotchPad screenshots, that felt like a modal window rather than an island: I cut the page by ~42%, reduced body text to 14–15 pt and row height to 30 pt. The most recent pass added **24 pt horizontal padding** (was 20), 12 pt below the notch and 18 pt at the bottom, plus a native Apple Liquid Glass treatment.
- **Native macOS look, Liquid Glass** — system SF typography (no rounded display face), the user's system accent colour, secondary-label hierarchy, hover row highlight, hidden separators, native push/glass button styles. On macOS 26+ the primary/secondary buttons use `.glassProminent` / `.glass`, the Now Playing chip, add field and transport controls use `.glassEffect` inside a `GlassEffectContainer`, with a quiet flat fallback on macOS 15. Everything is gated in `GlassSupport.swift`. No glass-on-glass.
- **Now Playing** — the second activity. A compact waveform (with the progress ring) appears while music plays. Hover opens the Now Playing page: album art, title / artist / album / source, elapsed/duration progress, and translucent back / play-pause / forward controls. A **Now Playing** chip in the Today header switches to the player; **Today** switches back. Starting playback switches the page automatically; stopping resets to Today. Reading uses the bundled **MediaRemoteAdapter** helper because macOS 15.4+ blocks direct MediaRemote metadata; controls use the adapter's `send` command. Polls once every 1.5 s on a utility queue.
- **Hover intent** — expand after 120 ms, collapse after 300 ms when the pointer leaves; click pins; Esc or click-outside retracts. Re-entering during the delay cancels cleanly.
- **Checklist** — tick from a real button click; writes only the bracket character at that line (`[ ]` → `[x]`), preserving the rest of the file. Text is editable by clicking it; `+ Add a line…` adds a checklist item. A file + directory watcher reloads external edits (including atomic editor saves).
- **Focus timer** — 25:00, bound to the active task, pause/resume/stop; survives sleep, quit and relaunch by storing an absolute deadline. On completion, the island expands to a short completion card with **Start 5:00 break** and **Done**; it auto-dismisses after 8 s.
- **Quick capture anywhere** — global `⌃⌥Space` hotkey (Carbon; no Accessibility permission). Opens the island and focuses the add field. Enter adds and (for hotkey capture) collapses again.
- **Menu-bar item** — Open LiveDoc, Quick capture, Choose document…, Create demo document, Open document, Reveal in Finder, Quit.
- **Focus hand-back** — after the island has made this accessory app active (e.g. to type in a field), collapsing reactivates the previously active app.
- **Motion system** — one animated `IslandShape`, spring timings from `Motion`, content transitions delayed behind the shape, shadow only after the shape settles, Reduce Motion switches to a short fade. See `Sources/LiveDoc/Types.swift` and `IslandView.swift`.
- **Accessibility** — every control appears in the AX tree (buttons, text fields, labels); full keyboard flow through the panel; hidden Edit menu so ⌘C/⌘V/⌘A work in fields.

### Not yet built

Settings window · launch at login · undo stack / conflict prompt · per-task due dates / calendar · battery/charging transient · daily rollover · URL live fields · macOS 27.3 ActivityKit Live Activity · iOS app · notarized distribution / Sparkle. The plan for these is in [docs/PLAN.md](docs/PLAN.md) and [docs/FEATURES.md](docs/FEATURES.md).

**Now Playing caveat:** the MediaRemoteAdapter self-test passes and the page was built and reviewed through the env-gated fixture (`LIVEDOC_FAKE_NOWPLAYING=1`). A real live-track read has not yet been verified because no media was playing while building.

## Architecture (short)

```
Sources/LiveDoc/
  main.swift             app entry (NSApp, accessory)
  AppDelegate.swift      status item, menu, document actions, debug states
  AppModel.swift         state machine, editing, timer orchestration
  IslandController.swift NSPanel, hover keyboard policy, global/local mouse monitors
  IslandView.swift       all SwiftUI content for compact / Today / Now Playing / transient
  NowPlayingModel.swift  MediaRemoteAdapter polling, JSON decode, transport controls
  GlassSupport.swift     Liquid Glass modifiers with macOS 15 fallback
  IslandShape.swift      animatable notch ↔ island path
  Types.swift            notch metrics, layouts, Motion tokens, Palette
  DocumentStore.swift    Markdown checklist store, minimal source-range writes, watcher
  FocusTimer.swift       persistent absolute-deadline timer
  GlobalHotKey.swift     Carbon ⌃⌥Space registration
  DebugLog.swift         opt-in file logging via LIVEDOC_LOG
Tests/LiveDocTests/      parser, store, shape and Now Playing JSON tests (11, all passing)
```

### The motion contract as built

| Interaction | Implementation |
|---|---|
| open | `.snappy(duration: 0.32, extraBounce: 0.08)` via `withAnimation` |
| close | `.smooth(duration: 0.24)`, no bounce |
| hover intent | 120 ms enter delay, 300 ms leave delay, both cancellable |
| content reveal | delayed opacity transition (0.16 s, +0.05 s delay) behind the shape |
| check / numeric changes | `.numericText()` transitions + short snappy tick spring |
| shadow | fades in 280 ms after expansion begins; gone immediately on collapse |
| one clock | the panel is fixed at 600 × 400 pt and never resizes; only the SwiftUI shape animates. When collapsed the window ignores mouse events — its transparent area cannot block the menu bar. |
| keyboard focus | `.nonactivatingPanel`, `canBecomeKey` gated by state; `makeKey()` only for editing; always resigns on collapse |
| reduce motion | model animations switch to `Motion.reduced` (0.12 s fade) |

## Verification notes (macOS 27.3, 2026-12-16)

- 11 unit tests pass (`swift test --disable-sandbox`).
- Manual: hover expand → real CGEvent click on a checkbox writes the file and updates the count → Esc collapses; start timer → pointer leaves → compact timer countdown keeps ticking → timer ends → short completion card with both glass buttons; hotkey opens focused add field, typing + Return appends the task and collapses; external `echo >> Today.md` appears live in the island; quitting and relaunching restores a running timer. Now Playing page was reviewed via the fixture: compact waveform → hover → player controls → Today chip switches pages → Today shows the Now Playing chip.
- MediaRemoteAdapter's own `test` command returns 0; a direct MediaRemote probe returned nil without media playback, which is the macOS 15.4+ restriction the adapter works around.
- Screenshots in `docs/screenshots/` were captured from the running app through Computer Use (window screenshots are transparent, composited on white).
- Product plan / research / sources: [docs/PLAN.md](docs/PLAN.md) · [docs/DECISIONS.md](docs/DECISIONS.md)
- The rest of the island (music, calendar, battery, design rules): [docs/FEATURES.md](docs/FEATURES.md)
- Reference notes (MacNotch, Droppy comparison): [docs/REFERENCES.md](docs/REFERENCES.md)
