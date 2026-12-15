# LiveDoc

**A dynamic-island-style living document for the MacBook notch.**  
Working prototype — SwiftUI + AppKit, macOS 15+, one plain Markdown file.

![LiveDoc expanded](docs/screenshots/expanded.png)

[compact](docs/screenshots/compact.png) · [expanded](docs/screenshots/expanded.png) · [focus complete](docs/screenshots/transient.png)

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

## What is implemented (v0.1)

- **Notch geometry from AppKit** — reads `NSScreen.safeAreaInsets` and the auxiliary top areas at runtime. On this Mac: **220 × 38 pt** notch in a 1800 × 1169 pt screen at 2×. A top-centre floating pill is the fallback on displays without a notch.
- **Three island states**
  - `dormant` — exactly the notch silhouette;
  - `compact` — notch width + 156 pt: ring, `3/7`, countdown (`376 × 38 pt`);
  - `expanded` — `520 × 316 pt` page; the timer-complete card uses a shorter `520 × 168 pt` shape.

  A first pass was 660 × 428 pt. After comparing BoringNotch's opened page (640 × 190 pt, `boringNotch/sizing/matters.swift`) and the Notchable / NotchPad screenshots, that felt like a modal window rather than an island: I cut the page by ~42% (area 282k → 164k pt²), reduced body text to 15 pt and row height to 30 pt.
- **Hover intent** — expand after 120 ms, collapse after 300 ms when the pointer leaves; click pins; Esc or click-outside retracts. Re-entering during the delay cancels cleanly.
- **Checklist** — tick from a real button click; writes only the bracket character at that line (`[ ]` → `[x]`), preserving the rest of the file. Text is editable by clicking it; `+ Add a line…` adds a checklist item. A file + directory watcher reloads external edits (including atomic editor saves).
- **Focus timer** — 25:00, bound to the active task, pause/resume/stop; survives sleep, quit and relaunch by storing an absolute deadline. On completion, the island expands to a short completion card with **Start 5:00 break** and **Done**; it auto-dismisses after 8 s.
- **Quick capture anywhere** — global `⌃⌥Space` hotkey (Carbon; no Accessibility permission). Opens the island and focuses the add field. Enter adds and (for hotkey capture) collapses again.
- **Menu-bar item** — Open LiveDoc, Quick capture, Choose document…, Create demo document, Open document, Reveal in Finder, Quit.
- **Focus hand-back** — after the island has made this accessory app active (e.g. to type in a field), collapsing reactivates the previously active app.
- **Motion system** — one animated `IslandShape`, spring timings from `Motion`, content transitions delayed behind the shape, shadow only after the shape settles, Reduce Motion switches to a short fade. See `Sources/LiveDoc/Types.swift` and `IslandView.swift`.
- **Accessibility** — every control appears in the AX tree (buttons, text fields, labels); full keyboard flow through the panel; hidden Edit menu so ⌘C/⌘V/⌘A work in fields.

### Not yet built

Settings window · launch at login · undo stack / conflict prompt · per-task due dates / calendar · daily rollover · URL live fields · macOS 27.3 ActivityKit Live Activity · iOS app · notarized distribution / Sparkle. The plan for these is in [docs/PLAN.md](docs/PLAN.md).

## Architecture (short)

```
Sources/LiveDoc/
  main.swift             app entry (NSApp, accessory)
  AppDelegate.swift      status item, menu, document actions, debug states
  AppModel.swift         state machine, editing, timer orchestration
  IslandController.swift NSPanel, hover keyboard policy, global/local mouse monitors
  IslandView.swift       all SwiftUI content for compact / expanded / transient
  IslandShape.swift      animatable notch ↔ island path
  Types.swift            notch metrics, layouts, Motion tokens, Palette
  DocumentStore.swift    Markdown checklist store, minimal source-range writes, watcher
  FocusTimer.swift       persistent absolute-deadline timer
  GlobalHotKey.swift     Carbon ⌃⌥Space registration
  DebugLog.swift         opt-in file logging via LIVEDOC_LOG
Tests/LiveDocTests/      parser, store and shape tests (8, all passing)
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

- 8 unit tests pass (`swift test --disable-sandbox`).
- Manual: hover expand → real CGEvent click on a checkbox writes the file and updates the count → Esc collapses; start timer → pointer leaves → compact timer countdown keeps ticking → timer ends → short completion card with both buttons; hotkey opens focused add field, typing + Return appends the task and collapses; external `echo >> Today.md` appears live in the island; quitting and relaunching restores a running timer.
- Screenshots in `docs/screenshots/` were captured from the running app through Computer Use (window screenshots are transparent, composited on white).
- Product plan / research / sources: [docs/PLAN.md](docs/PLAN.md) · [docs/DECISIONS.md](docs/DECISIONS.md)
- The rest of the island (music, calendar, battery, design rules): [docs/FEATURES.md](docs/FEATURES.md)
