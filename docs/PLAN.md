# LiveDoc — research & build plan

**Date:** 2026-12-16 · **Working folder:** /Users/xenotion/Desktop/livedoc · **Status:** research + plan; v0.1 prototype now built (see the repository README)

> **LiveDoc (working title)** — the page that lives in your MacBook's notch.
> One plain Markdown file is the source of truth. The island shows its pulse (progress, current task, a focus timer), and hover or click turns it into a small editable page — without switching apps.

---

## TL;DR

- The **Mac notch / Dynamic Island app** category is real and crowded, but almost everyone builds a *control center* (music, files, calendar, HUDs, AI-agent status). The closest things to a "living document in the notch" are **NotchPad** (Markdown notes + workspace, $9.99) and **Notchable** (tasks + focus timer, from $9.99). Neither is a **file-native, editable living page in the notch** — that is the wedge I would aim at.
- I could not find a product actually called **LiveDoc** in this category, so I'm treating it as your working name and defining the product below. If you meant a specific app, name it and I'll re-target this.
- **Recommended v1:** a native SwiftUI app plus an AppKit `NSPanel` overlay (the BoringNotch / DynamicNotchKit recipe), one user-chosen Markdown file, an expand-on-hover notch island, checkboxes, quick-add and one focus timer. **≈ 10 focused days** for one capable developer (+20% buffer).
- **Motion is the product (your priority):** the island is one continuous black shape that morphs out of the notch with interruptible Apple-style springs — not a card that pops in. Motion gets its own spec, acceptance tests, and the first two days of the schedule (below).
- **New and important — macOS 27.3 (Golden Gate):** Mac apps can now publish **native Live Activities** with ActivityKit. They appear in the Dynamic Island on the new OLED MacBook Pro and in the **menu bar** on other Macs. It is a great *companion* for a running focus session, but **not the primary surface**: no text fields, system-controlled layout, ≤ 8 hours, and on your M4 Mac it shows in the menu bar rather than in the notch.
- **Measured on your Mac today** (macOS 27.3, Xcode 27.2, Apple M4, 14" 3024×1964 display): a 1800×1169 pt screen at 2×, 38 pt top safe area, aux areas 790 pt each side → **notch = 220 × 38 pt**. Use those as test fixtures.

---

## 1. Assumptions

| Assumption | Basis | Confidence |
|---|---|---|
| "LiveDoc" is a working title, not an existing app to clone | Web searches found no notch app by that name; Livedocs.com is an unrelated data-analytics product | medium |
| You want a *living document*: one page, always reachable, with live state (progress, timer) | Best reading of "dynamic island style livedoc" | medium |
| Native Mac app, single user, local-first | "for my mac"; the whole category is native | high |
| This laptop is the M4 MacBook Pro with the built-in 3024×1964 display (a notch, not the new OLED Dynamic Island) | system_profiler + NSScreen probe on this machine | high |
| Swift is fine | Xcode 27.2 is installed; the category is Swift-first | high |

If you meant a particular app by "livedoc", send the name or link and I'll redo the clone analysis around it.

---

## 2. What already exists (Dec 2026)

### 2.1 Broad notch suites — the competition / the reference code

| App | Model | Why it matters | Takeaway |
|---|---|---|---|
| **BoringNotch** — 11.6k★ | free, GPL-3.0 | The reference notch hub: geometry, hover, animations, HUDs, media, shelf | Study its window recipe; don't copy its code into a closed-source app |
| **Atoll** — 5.5k★ | free, GPL-3.0 | "Dynamic Island for macOS", very full-featured, active | Same GPL caveat |
| **DynamicNotchKit** — 488★ | MIT Swift package, macOS 13+ | Small reusable `DynamicNotch` API over an `NSPanel` + SwiftUI; notch and floating fallback | Best head start for our island shell |
| **NotchDrop** — 2.1k★ | free, MIT | Drag-and-drop file shelf in the notch | Proved "the notch is a place to put things"; skip for v1 |
| **Alcove, NotchNook, DynamicLake, LookieLoo, MacNotch, NookX** | commercial suites | Set the polish bar: spring transitions, gestures, files, music, HUDs | Don't compete on breadth |
| **NotchStar** | $4 one-time | Small "ten tools" notch app; clearest public write-up of the NSPanel recipe | Main technical reference |

### 2.2 The closest competitors (read these before building)

| App | What it is | Price / requirements | What to learn |
|---|---|---|---|
| **NotchPad** — notchpad.app | Markdown notes, a full desktop workspace, notch quick-note panel, clipboard, snippets, sticky notes, MCP connections for Claude/Codex | $9.99 one-time for 3 Macs, 14-day trial; macOS 15+, Apple silicon; notch optional | Closest "live doc" today — but a big workspace. A **smaller, file-native living page** is sharper |
| **Notchable** | Tasks + focus timer in the notch; fast capture/sorting; music/files added in 2.3 | from $9.99 one-time, 3-day trial; macOS 14+ | Validates "capture → task → focus timer in the notch". Skip the AI sorting for v1 |
| **Notchpad** — notchpad.org (different app) | Always-on local notepad you type or dictate into, in the notch | free; macOS 14+ | People do want a plain note in the notch; editing is the feature |

### 2.3 The AI-coding island boom (context, not a v1 target)

**Vibe Notch** (formerly Claude Island, Apache-2.0, 2.5k★) · **CodeIsland** (MIT, 2.6k★) · **Open Island** (GPL-3.0, 2.1k★) · **MioIsland** · **xisland** · **Notchi** and more.

These project an AI coding agent's state (running / waiting / needs approval) into the notch, usually via hooks over a Unix socket. Same shape as LiveDoc — *state projected into the notch* — but for an agent instead of your page. Fastest-moving sub-segment of the category.

### 2.4 What the landscape says

1. The category is crowded at the "everything island" end and at "AI agent status". A **document-first, file-native island** is a clear, narrow niche.
2. Everyone uses the same interaction grammar: **hover → grow → act → retreat**. Users expect 60 fps spring motion and no focus stealing.
3. The free leaders are **GPL** (BoringNotch, Atoll, Open Island) — copying code pulls you under GPL. Safe building blocks are MIT/Apache: **DynamicNotchKit**, **NotchDrop**, **swift-markdown**, **KeyboardShortcuts**, **Sparkle**.
4. There is now a platform-native route (Live Activities, §4.1) — worth using selectively, not as the whole app.

---

## 3. Product definition

### Principles

1. **Document over dashboard** — one page, not a control center.
2. **Glance first** — the collapsed island makes sense in half a second.
3. **No app switching** — tick, add and time from the island.
4. **Calm by default** — hide when there is nothing to say; motion only when content changes.
5. **Plain text, no account** — works in any editor; "sync" is just where the file lives.

### The v1 demo (what "done" should look like)

1. At 08:50 the notch wears a small `3/7` and a focus glyph (compact state).
2. Hover → the black shape grows down from the notch: "Today · 3 of 7", the next three tasks, a `+ Add task` field.
3. Click a checkbox → it ticks in the island and in `Today.md`; editing the file in any editor updates the island within ~200 ms.
4. Type into `+ Add task` → ↵ → a new `- [ ]` line is appended; the count goes 3/7 → 4/8.
5. Start a 25:00 focus timer → collapse → the notch shows the task text + countdown. At zero the island expands briefly: "Focus done — next: Reply to Sam?" with `Start break` / `Dismiss`.
6. `⌃⌥Space` from any app → the island opens with the quick-capture field focused.
7. On an external, notch-less display the same island renders as a top-center black pill.

### Island states

| State | Entered by | Shows | Leaves by |
|---|---|---|---|
| `dormant` | default when nothing is active | nothing (window ordered out) | timer start, capture hotkey, hover |
| `compact` | running timer or an active task | leading: ring + `3/7`; trailing: timer or focus glyph. **Never wider than the notch** (a wider window swallows menu-bar clicks) | hover intent, click |
| `expanded` | hover intent (~150 ms) or click | 520 × 326 pt (v0.1; first pass 660 × 428): title, progress, task list, add field, timer button | pointer leaves (~300 ms), Esc, click outside |
| `editing` | click into a field / ⌘N | same, plus the panel becomes key so the caret works | Esc, focus lost, close — **always resign key** |
| `transient` | timer completion (later: due reminder) | one high-priority card with actions | 6–10 s, or a button |

```
         ╭───────────╮
         │   notch   │                  ← hardware notch (220 × 38 pt here)
         ╰─────┬─────╯
              ┌─┴────────────────────────────────┐
 ┌────────┐   │ Today                         3/7 │   ← expanded (520 × 326 pt)
 │ ◐ 3/7 ●│   │ ───────────────────────────────── │
 └────────┘   │ ☐  Ship the livedoc plan          │
   compact    │ ☐  Reply to Sam                   │
              │ ☑  Standup notes                  │
              │ ┌─────────────────────────────┐   │
              │ │ + Add a line…               │   │
              │ └─────────────────────────────┘   │
              │  ⏵ 25:00 focus      Open file ⌗   │
              └───────────────────────────────────┘
```

A concept frame is in [island-concept.png](island-concept.png).

**Motion** is the top-priority requirement — the full contract is the next section.

### Motion — the make-or-break requirement (top priority)

Animation is the most important part of this product — not polish added after the UI exists. It gets its own spec, its own acceptance tests, and the first two days of the schedule.

**What "Apple-native" means here** (Apple HIG Motion + WWDC23 *Animate with springs*):

1. **One continuous shape.** The black surface *is* the notch growing — one custom `Shape` whose width, height, corner radii and shoulder curves all interpolate. No cross-fade between a pill and a card; no pop-in view.
2. **Springs, not ease curves.** Springs are the only animation with continuous position and velocity and they can start from an existing velocity. Use SwiftUI's duration/bounce API (macOS 14+): about `.snappy(duration: 0.32, extraBounce: 0.08)` to open and a quicker, no-bounce spring to close (~0.24 s).
3. **Interruptible, velocity-preserving.** Reverse or re-enter mid-flight and it continues from the presentation value — no jump, no restart. State is the single source of truth and animation hangs off state changes; no one-shot `CABasicAnimation`, no `Timer`.
4. **Quiet content choreography.** Shape leads; content fades/rises 40–80 ms later; list rows stagger 12–20 ms; on close, content fades ~120 ms while the shape retracts. Counters use matched geometry between compact and expanded. Text must not reflow or ellipsise mid-swing.
5. **Animate only change.** Nothing moves at rest. Countdown digits animate only when their value changes. No looping glows, no idle particles.
6. **Accessibility is part of motion.** Reduce Motion → a ≤150 ms cross-fade, no scaling/overshoot. Motion is never the only feedback. Optional light `NSHapticFeedbackManager` `.alignment` on snap-open.
7. **120 Hz honest.** Motion is display-link driven, never a 60 Hz timer. Profile on this built-in display: during the morph, p95 frame < 8.3 ms (120 Hz) and no main-thread hitch.

**Motion tokens — starting values, to tune against a 120 fps reference capture (Apple does not publish Dynamic Island constants):**

| Token | Start value | Used for |
|---|---|---|
| `open` | `.snappy(duration: 0.32, extraBounce: 0.08)` (≈ response 0.34 / damping 0.82) | hover or click expansion; transient card |
| `close` | `.smooth(duration: 0.24)` or spring response 0.26 / damping 1.0 | retract — slightly quicker, no bounce |
| `hoverIntent` | 120 ms to open; 300 ms leave | avoids flicker when the pointer crosses the notch |
| `contentIn` | opacity 0→1 + 4 pt rise, `.easeOut(0.16)`, delayed 50 ms | title, list, controls |
| `rowInsert` | same spring as `open` + opacity | new task from quick-add; no list jump |
| `count` | `.contentTransition(.numericText())` | `3/7`, countdown seconds, focus minutes |
| `check` | SF Symbol `.symbolEffect(.bounce)` or a drawn tick | checkbox; the row does not move |
| `shadow` | fades in after the shape settles (~300 ms); out fast before close | avoids the black rectangle artifact |
| `transient` | open spring; auto-collapse after 6–8 s if the pointer is away | timer-done card |

**Things that break the illusion (each gets a test):** window frame and shape animating on separate clocks (torn edges); `withAnimation` before the view exists (pop instead of morph); text reflow while the container grows; shadow drawn before the shape settles; closing with alpha (still hit-tests); a hover-out animation left running; animation still on under Reduce Motion; a 60 Hz `NSTimer` shaping motion.

**The hard engineering bit — window frame.** SwiftUI can animate the content, but the `NSPanel` must also change size. The frame and the shape must come from the same spring. Prototype both in Phase 0 before choosing: (a) an oversize panel with hit-testing only on the visible shape (risk: it blocks clicks in the transparent area), or (b) resize the window per frame from the same spring clock (`CADisplayLink`, macOS 14+). Do not ship `NSWindow.setFrame(..., animate: true)` — it is a fixed ease curve and cannot be interrupted.

**Acceptance tests for the motion spike (sign off by eye and by capture):**

- 120 fps screen recording of the open: no frame over 16.7 ms during the morph; no torn edge on the shape.
- Interrupt at 25 / 50 / 75 % and reverse: no jump; settles within one spring.
- Hover in/out 5× fast: no flicker, no stuck state.
- Close while typing: focus returns to the previous app, no beep.
- Reduce Motion: no scaling, ≤150 ms cross-fade, everything still readable.

### V1 scope

**In**

- the **motion contract** above: one spring-driven morph, interruptible, Reduce Motion, 120 Hz budget
- one chosen `.md` file, remembered with a security-scoped bookmark
- standard Markdown checklists; checked ↔ unchecked writes to the file; derived progress; inline text edit
- active task = first unchecked (a `!now` marker overrides)
- quick add from the expanded island; global quick-capture hotkey (default `⌃⌥Space`)
- one focus timer bound to the active task: start/pause/resume/stop, survives sleep and relaunch, one completion card
- compact peek only while something is active; hidden otherwise
- notch + notch-less fallback; notched screen wins, otherwise a top-center pill on the main display
- menu-bar icon (Show, Quick capture, Choose file, Settings, Quit); settings for document, hotkey, display, launch at login
- accessibility labels, full keyboard operation; no telemetry, no network

**Later, roughly in this order**

1. calendar "next event" via EventKit; due dates
2. daily note template + automatic rollover (a properly *living* document)
3. `{{...}}` live fields: countdown, progress, date/time, URL JSON (weather, GitHub, Home Assistant)
4. **macOS 27.3 native Live Activity** for the running focus session
5. small iOS companion; iCloud sharing via the file itself
6. AI (summarize/reschedule) only after the core loop is good

**Non-goals:** replacing Notion/Obsidian; team wikis; a general notch suite (music, files, clipboard); HUD replacement.

---

## 4. Technical plan

### 4.1 The macOS 27.3 option — decide with eyes open

In macOS Golden Gate (27.x), Apple opened **ActivityKit** to Mac apps (the docs list ActivityKit as macOS 27.3+). Apple's 2026 Tech Talk *Bring Live Activities to Mac* says:

- a Mac app defines `ActivityAttributes` + a `ContentState`, and views in an `ActivityConfiguration` (WidgetKit/SwiftUI); it starts, updates and ends the activity with ActivityKit; buttons use **App Intents**
- on a Mac **with Dynamic Island** (the 2026 touch-OLED MacBook Pros) it blends into the top edge; on **other Macs** it appears in the **menu bar**
- the system controls the presentation: compact, minimal, expanded; **backgrounds are not customisable**; only one activity can be expanded
- it is for a task with a beginning and an end, **not more than 8 hours**; after ending it can stay up to 4 hours in the menu bar; there are no text fields

**Why it cannot be the main LiveDoc surface:** an editable living page is long-lived and needs a text field; a Live Activity is short-lived and glanceable; on *this* Mac it appears in the menu bar, not around the notch; we don't control pixel layout or hover.

**Why it is still worth adding (v1.x):** a **"Focus session live"** card in the system UI = a free polished home, also on the Dynamic Island of newer hardware. Spike it after the custom island shell works.

### 4.2 Stack

| Option | Verdict |
|---|---|
| **SwiftUI + AppKit `NSPanel` (recommended)** | the notch recipe needs a window level, collection behaviour and non-activating key handling that MenuBarExtra alone cannot give; native, light, instant startup |
| Electron / Tauri | no first-class `.nonactivatingPanel`, window level, Spaces semantics; 50–150 MB for a tiny overlay |
| SwiftUI `MenuBarExtra` only | no control of window frame or level; fine for the menu, not for the island |

Target **macOS 15.6+** (covers the notch MacBook generation); build with the Xcode 26/27 SDK; guard ActivityKit code with `if #available(macOS 27.3, *)`.

### 4.3 The notch window recipe (the crux)

Measured on this Mac: screen 1800×1169 pt at 2× → `safeAreaInsets.top = 38`, auxiliary top areas 790 pt each side → **notch width = 1800 − 790 − 790 = 220 pt, height 38 pt**. Always derive this at runtime from `NSScreen.safeAreaInsets`, `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`; never hard-code.

- `LSUIElement` / accessory activation policy (no Dock icon) + an `NSStatusItem` menu.
- `NSPanel` subclass: style `[.borderless, .nonactivatingPanel]`; `isFloatingPanel = true`; `hidesOnDeactivate = false`; clear, not opaque, `hasShadow = false`; `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`; `orderFrontRegardless()`.
- **Window level:** start with `.mainMenu.rawValue + 3` (27 on macOS 27 — the NotchStar and BoringNotch value). `.screenSaver` (1000) is the DynamicNotchKit / Apple-DTS-from-full-screen option. Decide in the spike after testing a full-screen app and another Space, and write the reason down.
- **Only while expanded**, add ~30 pt transparent margin for the shadow. When collapsed the window is exactly notch-sized and must not cover neighbouring menu-bar items. Hide with `orderOut`, never alpha 0 (a transparent window still hit-tests).
- **Key window only when typing.** `override var canBecomeKey: Bool { allowsKey }`; set `allowsKey = true` only for editing, call `makeKey()`, and `resignKey()` when the island closes. A `.nonactivatingPanel` receives keystrokes without activating the app. Install a hidden Edit menu so ⌘A/⌘C/⌘V/⌘X/⌘Z work in text fields — an LSUIElement app has no menu by default.
- **Hover:** a tracking area on the notch window plus a short hover-intent delay. Optionally a global **mouse** monitor for click-outside — mouse events need no Accessibility permission (global *key* events would; don't use them). No Accessibility prompt in v1.
- Recompute geometry on `NSApplication.didChangeScreenParametersNotification`; pick the screen with a notch (else main) and re-anchor.
- **Notch-less display:** a top-center black pill, same SwiftUI views.

A minimal panel:

```swift
final class NotchPanel: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear; isOpaque = false; hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }
}
```

### 4.4 Document engine

**File format — UTF-8 Markdown**, e.g. `~/Documents/LiveDoc/Today.md`:

```markdown
# Wednesday

- [ ] Ship the LiveDoc plan !now
- [ ] Reply to Sam
- [x] Standup notes
```

- Parse with Apple's **swift-markdown** (SPM; no UI dependency). Walk the AST for task-list markers and headings.
- Write the **smallest possible replacement**: flip just `[ ]` ↔ `[x]` in the parsed source range; add one line for quick add. Never re-serialise the document — never reformat what you didn't touch.
- **Change detection:** `DispatchSourceFileSystemObject` on the directory *and* the file (editors atomically replace files); debounce ~150 ms; reload and diff. Before a write, check modification date + content hash: if the file changed under you, reload instead of clobbering, and show a one-line notice.
- **Atomic writes** (temp file + replace), keep permissions. Test with TextEdit, Obsidian, VS Code.
- **Access:** `NSOpenPanel` → security-scoped bookmark (`.withSecurityScope`) stored in UserDefaults; start/stop `startAccessingSecurityScopedResource()`. Add `com.apple.security.files.user-selected.read-write` so the app is sandbox-compatible from day one.
- **Task identity:** hash of normalised text + duplicate ordinal for v1 (we edit by source range anyway).
- **Extra state** (timer deadline, chosen doc, hotkey) goes in UserDefaults / Application Support — not in the document. The timer stores an absolute deadline and is recomputed on wake.
- No database, no sync service. Put the file in iCloud Drive or a git repo and it just syncs.

### 4.5 Architecture / layout

```
livedoc/
  App/        LiveDocApp.swift, AppDelegate.swift, MenuBarController.swift, SettingsView.swift
  Island/     NotchGeometry.swift, NotchPanel.swift, IslandController.swift,
              IslandView.swift, NotchShape.swift
  Core/       DocumentStore.swift, DocumentParser.swift, TaskItem.swift, FocusTimer.swift
  Tests/      NotchGeometryTests.swift, ParserTests.swift, DocumentStoreTests.swift, IslandStateTests.swift
  docs/       PLAN.md, island-concept.png
```

- One `@MainActor` observable `AppModel` (document, UI state, timer); `IslandController` owns the window and an explicit state machine.
- Core (parsing, geometry, state machine) is UI-free and unit-tested with Swift Testing.
- Parsing off the main actor; file events on a utility queue → hop to main.
- Dependencies: **swift-markdown** (Apache-2.0); optionally **DynamicNotchKit** (MIT) for the first spike; **KeyboardShortcuts** (MIT) or Carbon `RegisterEventHotKey` for the global hotkey; **Sparkle 2** (MIT) for updates. Nothing else.
- Do not fork BoringNotch / Atoll (GPL-3.0, large). Use as reference. For a head start, start from DynamicNotchKit's sample.

### 4.6 Permissions & privacy

| Capability | Permission | Notes |
|---|---|---|
| draw the overlay, hover, click | **none** | NSPanel + tracking area; mouse-only global monitors need no permission |
| read/write the chosen doc | user-selected file | NSOpenPanel + bookmark; sandbox-safe |
| global quick-capture shortcut | **none** | Carbon hotkey / KeyboardShortcuts |
| launch at login | user action in Settings | `SMAppService.mainApp` |
| completion notifications (optional) | Notifications | ask only when the user enables them |
| calendar "next event" (later) | Calendar (EventKit) | only when that feature is on |
| screen recording / accessibility | **never in v1** | design around not needing them |

Local-only by default; no analytics. If a later "live URL" block fetches something, make it explicit per block.

### 4.7 Build, release, cost

- **Personal use:** free; run from Xcode; ad-hoc/dev signing.
- **Public download:** Apple Developer Program ($99/yr) → Developer ID signing → hardened runtime → `notarytool submit --wait` → staple → DMG. Sparkle 2 appcast on GitHub Releases (EdDSA keys). Homebrew cask optional.
- **Mac App Store:** sandbox is compatible, but don't bet v1 on reviewing an always-on-top overlay. Ship direct first.
- **Repo hygiene:** git init, MIT license if you want it reusable, README with GIF, fixtures for notch geometry.
- **Naming:** "LiveDoc" is a placeholder; check trademark/domain before shipping. Don't call it "Dynamic Island" (Apple's term); say "notch-style".

---

## 5. Roadmap — 10 focused days, then ship

| Phase | Build | Definition of done | Est. |
|---|---|---|---|
| **0 · Motion spike** | AppKit/SwiftUI harness: notch geometry + NSPanel; one `Shape` with animatable geometry; open/close springs; window-frame sync (both candidates); interrupt tests; 120 fps capture | Motion acceptance tests above pass; panel level/Space/full-screen tests pass; values recorded | 2 days |
| **1 · Shell + doc engine** | Menu bar app, file picker/bookmark, swift-markdown parse, checkbox write, quick-add write, watcher, unit tests | Toggle/add changes the file exactly; external edits reload; 20+ parser/store tests pass | 2 days |
| **2 · Island UI** | Expanded list, hover intent, click-outside, states, add field, keyboard nav, notch-less pill, focus/key handling | Demo GIF: hover → tick → add → Esc; never steals focus unless editing | 2 days |
| **3 · Live + capture** | Focus timer, compact state, completion card, global hotkey, wake/restart recovery | Timer survives sleep and relaunch; quick capture from another app in < 1 s | 2 days |
| **4 · Polish + ship** | Settings, login item, multi-display, accessibility, reduce motion, notarize, DMG, Sparkle, README | A friend can install it without instructions; a11y pass; no idle animation | 2 days |
| **5 · Later** | ActivityKit focus card; calendar; daily rollover; `{{live}}` fields; iOS | after a week of use | — |

Add ~20% buffer for macOS 27 overlay surprises. In evenings/weekends this is roughly 3–4 weeks.

### First experiments (before writing "the app")

1. **notchprobe** — print `NSScreen` geometry. **Done today:** 220 × 38 pt at 2× on an 1800 × 1169 pt screen.
2. **panelprobe** — the 15-line panel above. Check: level 27 vs screenSaver in full screen; menu-bar clicks still work; all Spaces; click-through when hidden; hover without stealing focus.
3. **editprobe** — a SwiftUI `TextField` inside a `.nonactivatingPanel`: type, ⌘C/⌘V, Esc, close → is the previous app still active? Treat failure here as blocking.
4. **motionprobe** — the animatable `Shape` + window-frame sync from Phase 0; record at 120 fps and interrupt at 25/50/75%. This is the one that decides whether the product feels right.

---

## 6. Test plan

**Unit (fast, no UI):** notch geometry from fixtures (220×38; 14"/16" variants; no notch; scaled display); parser (CRLF, tabs, nested lists, Unicode, unclosed checkbox, ordinary lists); source-range patch — toggling one box changes exactly that range; store (atomic write, external change, create `## Inbox`, conflicts); state-machine transitions; timer with an injectable clock.

**UI / simulation:** a debug flag `--fake-notch WxH` renders the island on an external display; drive `IslandController` with synthetic hover/click events (no real pointer); snapshot views with `ImageRenderer`; XCUITest for the menu-bar path; a golden state table.

**Manual matrix (macOS 27.3):** notch laptop + external display; scaled resolutions; multiple Spaces; a full-screen video app; Stage Manager; display disconnect while open; sleep/wake; lock/unlock; light and dark wallpapers; crowded menu bar; Reduce Motion; VoiceOver; two monitors with different heights.

**Motion measurement:** 120 fps screen recording + Instruments frame pacing; assert the motion acceptance tests above (no frame > 16.7 ms in the morph, p95 < 8.3 ms). Re-run them after every change to the island view.

**Budgets:** idle CPU ≈ 0 while dormant (no running timer, no animations); one absolute timer deadline (not a 1 Hz polling loop); memory < 100 MB; open latency < 150 ms; file round-trip < 250 ms. Measure with Instruments / `powermetrics` after each phase.

**"Don't lose my document" checklist:** edit during an external save; undo after restart; quit with an unflushed edit; permission revoked while running; iCloud Drive file temporarily evicted; symlinked file; file deleted and recreated; disk full (fail the write and say so).

---

## 7. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Motion doesn't feel Apple-native (window + content clocks drift, hitch, pop) | Phase 0 motion spike is the gate; one spring drives shape and window frame; frame-pacing capture; acceptance tests; tune against reference |
| macOS point release changes window-level / Spaces behaviour (there was a macOS 26.3 full-window hit-test regression) | documented APIs only; per-OS smoke checklist; a menu-bar fallback always works; no private SkyLight tricks |
| Focus stealing, or typing doesn't work in a non-activating panel | `canBecomeKey` gate; hidden Edit menu; resign on close; do the editprobe first; test while another editor is active |
| Overlay covers menu-bar items or steals their clicks | collapsed window exactly notch-sized; expanded starts only from intent; no wide transparent window |
| File conflicts / corrupted Markdown | source-range edits only, atomic write, pre-write hash, reload on conflict, undo, real fixtures |
| Energy drain from ticking timers or animations | one deadline timer; update text only on a boundary; no animation at rest; pause when the display sleeps |
| App Store rejection (window above menu bar, screen-saver level) | notarized DMG first; sandbox on from day 1 keeps the door open |
| Scope explosion (the incumbents ship 30 features) | v1 is a document: one page, checklist, timer. Ignore the shelf |
| Naming / legal | no Apple branding or "Dynamic Island" name; don't copy GPL code or assets; trademark search before release |
| It's already done (NotchPad / Notchable) | differentiate: file-native Markdown in your folder, editable in the island, no account, no workspace bloat |

---

## 8. Decisions I need from you

1. **Definition** — is "a Markdown file that lives in the notch (checklist + timer + quick add)" the right picture of a livedoc? If you had a specific app in mind, name it.
2. **Where the document lives** — your own folder as Markdown (recommended: Obsidian / VS Code / iCloud Drive all keep working), or an app-managed database?
3. **Editing in the island** — editable there (recommended), or view-only peek with a bigger window for edits?
4. **Ship target** — personal use (fastest, no cost) / public direct download (notarize, $99/yr) / App Store later?
5. **macOS floor** — 15.6+ (recommended), or 27.3+ only (simplifies, enables native Live Activities)?
6. **ActivityKit** — want the system Live Activity companion for the focus timer soon, or defer it to after v1?
7. **Naming** — keep "LiveDoc" as the working name, or pick something less generic?

**My default if you just say "go":** macOS 15.6+, a Markdown file you choose, editable island, personal-use first, ActivityKit deferred to v1.x, working name LiveDoc. Start with the Phase 0 spike.

---

## 9. Sources (accessed 2026-12-16)

**Apple**
- [HIG — Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities)
- [Bring Live Activities to Mac — Tech Talk, 2026](https://developer.apple.com/videos/play/tech-talks/111467/) · [transcript](https://nonstrict.eu/wwdcindex/tech-talks/111467/)
- [ActivityKit updates (June 2025: Live Activities in the Mac menu bar)](https://developer.apple.com/documentation/updates/activitykit)
- [ActivityKit documentation (macOS 27.3 availability)](https://developer.apple.com/documentation/activitykit)
- [NSWindow.Level](https://developer.apple.com/documentation/appkit/nswindow/level-swift.struct) · [NSScreen.safeAreaInsets](https://developer.apple.com/documentation/appkit/nsscreen/safeareainsets) · [NSScreen.auxiliaryTopLeftArea](https://developer.apple.com/documentation/appkit/nsscreen/auxiliarytopleftarea) · [NSEvent.addGlobalMonitorForEvents](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents(matching:handler:))

**Implementations**
- [DynamicNotchKit](https://github.com/MrKai77/DynamicNotchKit) (MIT) — `DynamicNotchPanel.swift`, `NSScreen+Extensions.swift`
- [BoringNotch](https://github.com/TheBoredTeam/boring.notch) (GPL-3.0) — `BoringNotchWindow.swift`
- [Atoll](https://github.com/Ebullioscopic/Atoll) · [NotchDrop](https://github.com/Lakr233/NotchDrop) (MIT) · [Vibe Notch](https://github.com/farouqaldori/vibe-notch) · [CodeIsland](https://github.com/wxtsky/CodeIsland) · [Open Island](https://github.com/Octane0411/open-vibe-island)
- [NotchStar — NSPanel above the menu bar in Swift (2026-11-04)](https://www.notchstar.com/blog/nspanel-above-the-menu-bar/)
- [Notch / island tools landscape](https://github.com/ChenSiWu/notch-island-tools)
- [macOS overlay APIs — verified research notes](https://github.com/franzenzenhofer/big-arrow-on-the-screen/blob/main/docs/research/2026-10-08-macos-overlay-apis-and-prior-art.md)

**Competitors**
- [NotchPad — notchpad.app](https://notchpad.app/) · [Notchable](https://notchable.com/) · [Notchpad — notchpad.org](https://www.notchpad.org/) · [NotchNook](https://lo.cafe/notchnook) · [Alcove](https://tryalcove.com/) · [DynamicLake](https://www.dynamiclake.com/)

**News**
- [MacRumors — macOS 27.3 Brings Live Activities to Macs Without Dynamic Island (2026-11-04)](https://www.macrumors.com/2026/11/04/macos-27-3-live-activities-in-menu-bar/)

**Local measurement (this Mac, 2026-12-16)**

| Metric | Value |
|---|---|
| macOS / Xcode | 27.3 (26C5035r) / Xcode 27.2 (27B52) |
| Chip | Apple M4, arm64 |
| Built-in display | Color LCD, 3024×1964 px, 2× |
| NSScreen frame (pt) | origin (0,0), 1800 × 1169 |
| visibleFrame (pt) | origin (0,76), 1800 × 1054 → menu bar ≈ 39 pt |
| safeAreaInsets.top | 38 |
| auxiliaryTopLeftArea | x 0, y 1131, 790 × 38 |
| auxiliaryTopRightArea | x 1010, y 1131, 790 × 38 |
| **notch (derived)** | **220 × 38 pt**, centered |
