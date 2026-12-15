# LiveDoc — the rest of the island: features, sources, design rules

_Updated 2026-12-16. Companion to [PLAN.md](PLAN.md) and the repository README._

> **Status:** Now Playing is now built (MediaRemoteAdapter source, page switch, compact waveform, Liquid Glass transport controls). The Today page is 520 × 326 pt; the player is 520 × 248 pt. Calendar, battery and the rest below are still roadmap. The UI now uses system accent/SF typography and Liquid Glass on macOS 26+ (`GlassSupport.swift`).

## 1. What the other apps actually ship

| App | Beyond a checklist / note |
|---|---|
| **BoringNotch** (GPL, 11.6k★) | now playing with album art + visualiser, calendar, reminders, file shelf + AirDrop, mirror, battery/charging, HUD replacement (volume/brightness), gesture controls, notch sizing |
| **Atoll** (GPL, 5.5k★) | media, system status, live activities, lock-screen widgets, shelf, clipboard, calendar, timers |
| **Notchable** (commercial) | tasks, focus timer, music, file shelf |
| **NotchNook** (commercial) | media controls, calendar events, file shelf, camera preview |
| **NotchPad** (commercial) | notes, markdown workspace, clipboard history, snippets, sticky notes, AI/MCP connections |
| **AI coding islands** (Vibe Notch, CodeIsland, Open Island…) | agent status, approval prompts, session list, quota |
| **DynamicLake, Alcove, MacNotch, NookX…** | same broad suite: playback, HUDs, files, calendar, timers |

Source: the landscape survey and product pages gathered in [PLAN.md](PLAN.md) §2. These are table-stakes in the category. A "clone" that is only a checklist will look like a demo.

**But** copying all of them turns LiveDoc into a worse BoringNotch: 30 unrelated mini-apps, a big settings tree, a cluttered expanded page. The answer is to make them **optional live activities** of the island — not new pages of the document.

## 2. The model: an IslandActivity, not more screens

One island, one expanded card at a time. The document is the home activity; other features are **live activities** that appear in the same surface and share the same motion.

```
IslandActivity (id, kind, priority, compact leading/trailing, expanded card, controls)
├── Today (the LiveDoc checklist)        — always available (home)
├── Focus timer                           — running → owns the compact trailing slot
├── Now Playing (music)                   — playing → compact media + expanded player
├── Next event (calendar)                 — when within N minutes
└── Transient (timer done, charging, …)  — always wins, auto-dismisses
```

Rules:

- **Priority** `transient > timer > now playing > today`.
- The **compact** slot has one leading and one trailing element. The leading stays the `3/7` ring; the trailing is the highest-priority live item (timer `24:59`, music bar, calendar time).
- The **expanded** page stays one size family: Today = 520 × 326, Now Playing = 520 × 248, transient = 520 × 180. No card ever becomes a window-sized panel.
- Switching activity is a small **chip/pill** in the header ("Today · Now Playing · 2"), not a new window. One tap or ⌘1/⌘2.
- Nothing animates at rest except the data itself (a timer digit, an equaliser). Everything still obeys the motion contract.

## 3. Priority list and realistic effort

| Priority | Feature | What it needs | Effort | Verdict |
|---|---|---|---|---|
| **P0 — next** | **Now Playing** | MediaRemote via the MediaRemoteAdapter helper (macOS 15.4+ blocks direct metadata reads); title / artist / album art / elapsed / rate; play-pause / next / previous | 1–1.5 d incl. adapter | Do it. It is the #1 signature feature of the category |
| **P1** | Next calendar event | EventKit, one permission prompt; read-only; show within X min | 0.5 d | Do it — useful, small surface |
| **P1** | Battery / charging | IOKit power source; show on attach / detach | 0.3 d | Do it; fits the transient lane |
| **P2** | Clipboard history | NSPasteboard changeCount polling (no permission); last N text items | 1 d | Later; already crowded in NotchPad |
| **P2** | File shelf / drop | draggingEntered in a drop NSView, copy-on-drop, drag-out | 1–2 d | Later; big feature, separate lane |
| **P3** | Volume / brightness HUD | private CoreAudio + DisplayServices, event taps | 1–2 d | Fragile/private; only if we miss it |
| **P3** | System stats (CPU/RAM/disk) | host_statistics, IOKit | 0.5 d | Nice, low priority |
| **P3** | Mirror / camera | AVCapture + camera permission | 1 d | Privacy-heavy; skip for now |
| **P3** | AI coding agents | hooks, sockets, approvals | large | Different product; don't bloat v1 |
| **P3** | Notes / notes-workspace | — | — | That is NotchPad's territory — we are already the doc |

**Recommended v0.2 scope:** Now Playing + next calendar event + battery/charging. That gives the island its "living" feel without becoming a suite.

## 4. Now Playing — concrete design

**Data (from MediaRemote):** `kMRMediaRemoteNowPlayingInfoTitle`, `…Artist`, `…Album`, `…Duration`, `…ElapsedTime`, `…PlaybackRate`, `…ArtworkData`; commands via `MRMediaRemoteSendCommand` (toggle = 2, next = 4, previous = 5). I verified the symbols and keys exist on this macOS 27.3 install — but since macOS 15.4 a plain app calling MediaRemote no longer receives the metadata (BoringNotch issue #417; play/pause control kept working). The established workaround is **ungive/mediaremote-adapter**: bundle its helper framework plus its perl script and call `/usr/bin/perl ... stream` (the entitled system perl does the read); a maintained Swift-package fork exists. Budget about a day for this adapter work. Direct `MRMediaRemoteGetNowPlayingInfo` returned `nil` in my probe with no media playing, so this needs a real playback test once a track is running.
Fallback if we don't want to bundle the adapter: ScriptingBridge to Music + Spotify — but that needs an Automation prompt and covers only those two apps (no browser/YouTube).

**Compact (376 × 38)**
- If a timer is also running: leading `◐ 3/7`; trailing `24:59` plus a tiny album-art square before it.
- If music is playing and no timer: leading `◐ 3/7`; trailing `♪ 24:59`-style equaliser glyph (3 bars, only animate while playing). Album art is the leading glyph, optional.

**Expanded Now Playing — 520 × 248**
```
  ┌──────────────────────────────────────────────────────┐
  │  ████   Song title                         1 of 4    │
  │  ████   Artist · Album                              │
  │  ████                                                │
  │  ──────────────────────────────────────────────────  │
  │  1:12                                     −1:48      │
  │              ⏮        ⏸        ⏭                     │
  │  Today ⌄                                  Open app   │
  └──────────────────────────────────────────────────────┘
```
- 72–80 pt album art with 12 pt radius; 20 pt title; 13 pt artist; 2.5 pt progress bar; 20 pt controls.
- The **Today** chip at the bottom-left is the activity switcher. When music starts playing, the hover page can stay Today but shows a small "Now Playing · Song" chip in the header; clicking it swaps to the media card.
- Controls: play/pause, next, previous. No scrubbing in v1 (media seek via MediaRemote is messy).

**Interactions with the motion contract:** same shape morph; the player's content cross-fades with the active page (no extra window); switching activity is a cross-fade with a shared card silhouette, not a new panel.

## 5. Spacing / design rules to hold this together

These are the rules I would now enforce in code review (the current v0.1 already follows most of them after the shrink):

| Token | Value | Used for |
|---|---|---|
| page padding | **20 pt** horizontally, 8 below the notch, 14 bottom | all expanded pages |
| grid | **4 pt**, gaps in **8 / 12** only | everything |
| type | **22 bold** page title · **15 medium** row · **13** meta · **12.5** buttons · **10** pill · **9.5 now** | one scale, no 17/26 leftovers |
| row | **30 pt** high, **10** gap, 20 pt checkbox | task / track list |
| surface | one black shape; **only one inner surface** (the add field) | no card-inside-card-inside-card |
| radii | top 20 / bottom 28 (island) · 11 (field) · 6 (checkbox) | all continuous curves |
| max size | Today **520 × 326** · player **520 × 248** · transient **520 × 180** · compact **376 × 38** | no page is taller than 28 % of this screen |
| breathing | title → bar 9 · bar → list 8 · list → add 12 · add → footer 8 | no touching baselines |
| density | max 4 visible rows, then scroll; one line per row | never wrap task text |

Also: no decorative borders, one accent colour (mint #7BE2C1), secondary text ≥ 4.5:1 on black, hover only for actionable things, no pointer cursor changes except text fields, and every new activity must reuse the same outer padding/type scale rather than introduce its own.

## 6. What I would do next

1. Add `IslandActivity` protocol + `ActivityCenter` (priority + switcher).
2. Build the **Now Playing** activity from MediaRemote and wire the compact slot.
3. Add the calendar event + charging transient.
4. Re-run the motion acceptance tests for every new page size (no new animations without a token).
5. Take a fresh screenshot of the Today page and the player side by side; compare once more to BoringNotch / Notchable before adding anything else.

**Question for you:** do you want Now Playing only (the doc stays the home), or the full "every open activity can take over the compact slot" model above? I recommend the latter, but starting with music.


## 7. Sources

- [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) — the macOS 15.4+ now-playing access workaround (perl + helper framework)
- [BoringNotch issue #417 — Now Playing no longer working after macOS 15.4](https://github.com/TheBoredTeam/boring.notch/issues/417)
- [BoringNotch sizing/matters.swift](https://github.com/TheBoredTeam/boring.notch/blob/main/boringNotch/sizing/matters.swift) — opened notch 640 × 190
- [BoringNotch README](https://github.com/TheBoredTeam/boring.notch) — feature list
- [Notchable](https://notchable.com/), [NotchPad](https://notchpad.app/), [Atoll](https://github.com/Ebullioscopic/Atoll) — feature pages from the landscape survey
