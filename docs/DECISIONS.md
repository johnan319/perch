# Perch — decision sheet

Reply with the numbers, or just say "go" for the recommended defaults.

> Public Perch versioning starts at **v0.0.1**. The named sections below are development-pass notes from before the first public release; their old working numbers are intentionally not release versions.

> **Product thesis:** Perch is a macOS Dynamic Island — a live, hoverable notch surface for activities (Now Playing, calendar, timer, battery, quick capture). The Markdown checklist is one activity fed by a plain file; it is not the product definition. Classify future work by whether it makes the notch feel like a better system surface first.

| # | Decision | Recommended default | Your choice |
|---|---|---|---|
| 1 | **Definition** — a Markdown file in the notch (checklist + timer + quick add)? If you meant a specific app to clone, name it here: | this definition | |
| 2 | **Where the document lives** — own folder as Markdown / app-managed database | own folder, Markdown | |
| 3 | **Editing in the island** — editable there / view-only peek | editable | |
| 4 | **Ship target** — personal use / public direct download / App Store later | personal use first | |
| 5 | **macOS floor** — 15.6+ / 27.3+ only | 15.6+ | |
| 6 | **macOS 27.3 Live Activity** companion for the focus timer — soon / after v1 | after v1 | |
| 7 | **Naming** — "Perch" / something else | Perch | |

Default path if you say "go": **macOS 15.6+, a Markdown file you choose, an editable island, personal-use first, ActivityKit after v1, name Perch — start with the Phase 0 spike.**

## Product-completion choices

- **Undo is document-level, not a merge UI.** Toggle, text edit and add push one in-memory snapshot; the footer arrow and ⌘Z undo it. History is cleared whenever the disk is reloaded, and a write attempted against unseen external content is refused until the user retries on the reloaded file. This is intentionally conservative: never overwrite the other editor's bytes.
- **Settings is one small native window, not a preference tree.** Document actions, three quick-capture presets and `SMAppService` launch-at-login fit in 460 × 640. A full shortcut recorder is deliberately deferred.
- **First run is honest about the file.** A welcome window offers the demo checklist or an existing Markdown file; it is skipped in dev runs via `PERCH_DATA_DIR` and remembered in `perch.didOnboard`.
- **Header hierarchy follows the reference.** Today gets an uppercase `TODAY` module eyebrow; the Now Playing chip stays on the right. Focus is no longer the loudest control: it is a secondary glass button with an accent label, and undo/redo appear only when available.
- **Unavailable media controls are disabled.** We parse MediaRemote's `supportedCommands`, so a one-track Apple Music library does not present a fake Forward action.

## Next activity and the gutter fix

- **Padding is measured from the silhouette, not the bounding box.** `IslandShape` tapers 20 pt inward at mid-height in the expanded state (10 pt compact). Breakpoint geometry is now: expanded content uses 44 pt from the box (20 taper + 24 visible), compact uses 22 pt (10 + 12). Using `24` simply meant the visible gutter was ~4 pt — the padding looked absent because it was hidden inside the transparent corner taper.
- **Calendar asks only from Settings.** The first-run flow does not prompt. The user clicks **Connect Calendar…** in Settings; full EventKit access is read-only, shows the next non-ended event inside a rolling 24 h window, and includes all-day entries. No event writing, notifications, or Calendar replacement.
- **A launch-path caveat is surfaced in-product.** TCC only offered the Calendar prompt when the app was launched through LaunchServices (`open build/Perch.app` / double-click). A direct `run-dev.sh` exec got `granted = false` with `.notDetermined`; Settings now explains that instead of looking like a no-op.
- **Battery transient is event-driven, not a dashboard.** IOKit's power-source notification triggers a 3 s card only when AC connect state flips. It reports level and IOKit time-to-full/time-to-empty; low-battery alerts and a persistent percent widget are deferred.
- **Battery monitor uses IOKit's run-loop source.** The old listener watched `com.apple.system.powersources.source` on local `NotificationCenter`, but that is a distributed notification, so plug/unplug events could be missed. `BatteryMonitor` now installs `IOPSNotificationCreateRunLoopSource` on the main run loop (plus a wake refresh).
- **One transient lane.** Timer completion and battery notices share `transientText/Subtitle/Kind`; timer completion wins if one is already showing. After a state batch SwiftUI needs one more `objectWillChange.send()` for the completion card to appear reliably; this is explicit in `AppModel`.

## Immediate hover, one beat

- **Removed hover intent timers.** Hover is immediate in both directions: pointer-in calls `expand` on that mouse-move event; pointer-out collapses on that event when the island is unpinned and not editing/transient. The prior 120 ms enter / 300 ms leave waits were the reason it did not feel automatic. Inside-click pin was also removed: it silently cancelled unhover after every task click. Pin is now explicit (click the collapsed notch, or menu **Open Perch**); Esc and click-outside still retract.
- **Content no longer trails the shape.** The fade now starts with the transition (0.16 s in, 0.10 s out) instead of waiting another 50 ms after a 120 ms gate. The shape springs themselves stay 0.32 s open / 0.24 s close; the stale second act was what made the motion read as fast then slow.
- **Verified latency.** `PERCH_LOG` after a real CGEvent hover move: enter→expanded 0.18 ms, leave→dormant 0.34 ms.

## Slower main spring

- Slowed the open/close motion after direct feedback: open `snappy` 0.32 → 0.40 s (same small bounce), close `smooth` 0.24 → 0.30 s, content fade 0.16 → 0.20 s in / 0.10 → 0.12 s out, page crossfade 0.16 → 0.18 s. Shadow delay follows the longer shape by moving 280 → 340 ms. Hover response has no delay and is unaffected.

## Per-Space island

- **Swiping Spaces hides the whole island.** The old `canJoinAllSpaces` + `stationary` collection behavior made it follow every desktop. The panel is now `.managed` on one Space at a time; as a result a Space switch naturally leaves it behind. `pointerMoved`/global clicks require `panel.isOnActiveSpace`, so a hidden panel cannot be opened by hover on another Space.
- **Explicit open re-homes the panel.** `NSWindow.moveToActiveSpace` did not work for a `.nonactivatingPanel`; a direct experiment showed `isOnActiveSpace` stayed false after `orderFrontRegardless` and `makeKey`. `bringToActiveSpaceIfNeeded()` instead rebuilds the panel (same host, model and state) on the active Space at menu Open / quick capture time. That is the only path that moves it; swiping never does.
- Verified with actual Space changes: window disappeared on another Space, returned with the original Space, hover there was inert, hotkey there rebuilt and showed it, and the hotkey brought it back after returning.

## Lock Screen Now Playing (opt-in)

- **Separate lock-screen window, not the notch panel.** A 500 × 136 bottom-centred glass music card uses the existing MediaRemote payload: art, title/artist/album, progress and the same transport commands. It is shown only while `isLocked && settings.lockScreenMusic && nowPlaying != nil`, hides on unlock, and the notch hover monitor is suppressed while locked; the island collapses on lock so it cannot come back expanded. Settings has an opt-in **Lock Screen** toggle (default off).
- **Lock Screen elevation is private.** We create a SkyLight absolute-level space (400, NotificationCentre-at-screen-lock level) and add the panel window to it; no public API lets a third-party app draw on the lock screen. Without the private call it remains a very high-level window (preview-only evidence). This is not App-Store-safe and needs an actual lock/unlock smoke test before claiming done; our environment only verified the `PERCH_FAKE_LOCKED=1` preview (window + layout + controls visible).
- **Not ActivityKit.** macOS Live Activities go to the menu bar and the Mac doesn't offer the iOS-style third-party lock-screen widget families; that path is explicitly not used.

## Stable code requirement for TCC (Calendar)

- Ad-hoc signed builds default to a cdhash-based designated requirement, so every new build/update changed the requirement and macOS TCC logged `Failed to match existing code requirement` for `kTCCServiceCalendar`, disconnecting Calendar after updates. `scripts/build-app.sh` now signs with a stable `designated => identifier "local.perch.prototype"` requirement so future rebuilds/in-app updates keep the same TCC identity. One re-grant is needed after switching from the old cdhash-signed build.

## Expanded island stroke

- The expanded island's 1 pt highlight stroke starts fully transparent at the top edge and fades in down the sides/bottom. The old 30% white top stop sat on the screen edge and rendered as a stray white line across the top of the display.

## Test architecture

- **Three layers.** `Tests/PerchTests` is the fast pure-logic target; `Tests/PerchIntegrationTests` exercises real file-backed stores, timer persistence, `AppModel` wiring and `UpdateController` over a mock `URLProtocol`; `Tests/E2E` + `scripts/test-e2e.sh` runs live app scenarios against an isolated copy with its own bundle id (`local.perch.e2e`). Scripts `test-unit.sh`, `test-integration.sh`, `test-e2e.sh` and `test-all.sh` wrap the layers, and GitHub Actions runs unit + integration.
- **Test seams stay in production code paths.** `AppModel` accepts an injected document URL and defaults; `FocusTimer` accepts a defaults suite; `UpdateController` accepts a feed URL and URLSession; E2E uses the existing `PERCH_*` debug env seams and log. No separate test-only app implementation.

## Configurable focus length

- **Focus session length lives in `FocusTimer` (`perch.focusMinutes`).** Settings → Focus timer uses a 5-minute-step stepper from 5 to 180 minutes; the Today footer button and its tooltip show the preferred duration (`Focus 45:00`). The value persists across launches and applies to the next session, not an already-running timer; breaks remain 5 minutes.

## Delete a task

- There was no delete control. Added a small **trash** button at the trailing edge of every task row (dim at rest, full on hover) and a right-click **Delete Task** menu. Both delete exactly the task's source line via `DocumentStore.deleteTask`; `commitMutation` records an undo snapshot, so ⌘Z restores it. Deleting the `!now` line naturally re-selects the next active task.

## Compact music indicator

- The repeating `.symbolEffect(.variableColor)` was removed because it restarted on every `NowPlaying` publish (1.5 s cadence) and blinked. The compact indicator is now a custom four-bar equaliser animated by Core Animation layers (`CABasicAnimation` with autoreverse and staggered timings). That keeps motion on the display refresh clock instead of SwiftUI body updates, and it only starts/stops when playback changes, never on polls.
- `NowPlayingSource` preserves the previous artwork payload when the MediaRemote adapter omits art on a poll for the same track, and `CompactArtwork` caches the decoded `NSImage` by data change. This prevents the tile from briefly falling back to the music-note placeholder.

## In-app updates

- **Pull, not push.** A local app has no listening endpoint, so `UpdateController` checks GitHub's latest release on launch, every 6 hours, and after wake (plus manual check in Settings/menu). It compares the release tag numerically with `CFBundleShortVersionString`.
- **Install stays in Perch.** When a newer release is found, the island shows an update card (also accessible from the menu bar item and Settings → Updates). Installing downloads the `Perch-*.dmg`, verifies the release `.sha256` (or GitHub asset digest), mounts it read-only, validates bundle identifier/version and `codesign --verify --deep --strict`, stages the new bundle beside the current one, then quits while a tiny shell helper swaps bundles and reopens Perch. There is no browser/DMG drag step for updates.
- **Checksum required.** Release assets must include both `Perch-<version>.dmg` and `Perch-<version>.dmg.sha256` (the existing release script already produces and uploads both).
- **Public releases only.** `releases/latest` is used, so prereleases are ignored and the newest version is taken from the release tag.

## App icon refresh (v0.0.2)

- The old icon showed a literal `3/7` counter plus page-dot chrome and a borderless top notch; neither age well (the count is arbitrary, and it disappears at 16 px). Replaced the centre with one confident, rounded white check inside a single luminous mint-to-cyan progress arc, on a deeper teal-navy gradient.
- Kept the top-centre notch cut-out as the Mac signature. Removed the tiny camera dot and page dots. The glyph is now a plain geometric mark that works from 16 px to 1024 px.
- Added `Resources/AppIcon.svg` plus `scripts/build-icon.sh` (rsvg-convert + iconutil) so the 16→1024 px iconset is reproducible. The Settings header and welcome screen now use the compiled app icon instead of the generic checklist tile.

## DMG design (v0.0.3)

- Replaced the plain `hdiutil` folder image with a designed Finder window built by `dmgbuild` (no Finder/AppleScript automation). A light mint-paper gradient backdrop with a quiet island contour, the Perch wordmark and one clear dotted arrow makes the install gesture obvious.
- The DMG contains only `Perch.app` and the `/Applications` drag target. Fixed icon centres at (170, 222) and (470, 222) in a 640 × 420 window; `Drag to install` hint; retina `@2x` background; version in the corner; Perch as the volume icon.
- `Resources/dmg-background.svg` + exported settings live in `scripts/dmg-settings.py`; `scripts/build-dmg.sh` rasterises the background, builds the image, mounts it to check the app, background and volume icon, then writes the SHA-256. LICENSE is now also inside the app bundle.

The finished Finder window: [docs/screenshots/perch/dmg.png](screenshots/perch/dmg.png).

## Island follows across Spaces

- **Reversed the per-Space behavior.** The panel now uses `.canJoinAllSpaces` + `.stationary` + `.fullScreenAuxiliary`, so the live document follows across desktops, Spaces and full-screen apps. Hover and click work on the active Space without a per-Space guard; explicit Open / quick capture raises the existing panel rather than rebuilding it.

## Content and silhouette in sync

- **Content inherits the presentation animation.** Compact and expanded text now use a plain `.opacity` transition instead of fixed 0.20 s / 0.12 s fades, so the copy expands and retracts with the same 0.40 s open / 0.30 s close spring as the island silhouette.
- **The clipping mask lives on the animated parent.** The mask inside the transitioning expanded view kept its old expanded geometry, so text could ghost outside the shrinking shape or appear before the black shape grew. The parent now masks the whole content stack with the current animating `IslandShape`, keeping text clipped to the silhouette throughout hover transitions.
- **Content layers stay mounted.** SwiftUI removes transition snapshots outside a parent mask, so compact and expanded content now remain mounted and just animate opacity between 0 and 1. That removes the unmasked ghost snapshot during hover open/close.
