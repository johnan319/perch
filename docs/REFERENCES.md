# Reference notes — MacNotch + the Droppy comparison

_Reviewed 2026-12-16 from the live sites (Safari, macOS 27.3)._

Sources: [macnotch.io](https://macnotch.io/) · [getdroppy.app/blog/best-mac-notch-apps-2026](https://getdroppy.app/blog/best-mac-notch-apps-2026)

## macnotch.io — a modular dashboard in the notch

- MacNotch presents itself as a **modular dashboard**: Dashboard, Media, Lock screen music, Calendar, Todo, Notes, Pomodoro, Day Progress, Screen Time, Health, Weather, Notifications, AI Coding (Beta), Code hosting, Translation, Module windows, Live Activities, Drop Actions, Shelf… all optional.
- Its hero preview is a **live activity**: the collapsed notch shows **album art on the left** and a **tiny waveform on the right**; the expanded module is a lightly frosted, glassy card with a status dot and a small module label. Module tabs are pill buttons; a compact icon dock sits below the notch.
- The Media module has a “Media · Apple Music” eyebrow, track title / artist, small album art, progress, transport controls, lyrics and a lyrics button.
- The Todo module is denser than ours: sidebar filters (All / Active / Done), a top toolbar, due dates. It is powerful, but not the direction we want for a calm living document.

### What we took from it

| Reference idea | What we did |
|---|---|
| Live activity shows album art at the left edge and waveform at the right | The compact bar now shows an **18 pt album-art tile + 1/4 count** on the left and the waveform on the right while music is playing |
| “Media · Apple Music” module framing | We show **NOW PLAYING** + source name (Spotify / Music) and a glass **Now Playing** chip in the Today header |
| Module switching | Kept to one chip + a **Today** back button instead of MacNotch's 19-icon dock — restraint matters |
| Frosted glass / light sheen | We keep the island black (legibility, Dynamic Island identity) and apply Liquid Glass to the controls, field and a subtle rim highlight instead of making the whole card translucent |
| Dense controls | We deliberately do not copy the Todo filters, lyrics and 19-module dock — the doc page stays single-column |

## The Droppy comparison — what the category values

The article compares Droppy, Alcove, NotchNook, The Boring Notch, Atoll and DynamicLake Pro. Useful conclusions:

- **Now Playing is near-universal.** The differentiators are lyrics, a visualiser and an Up Next queue.
- **Alcove is the native-feel benchmark**: “deliberately minimal”, media + system feedback only, no shelf/clipboard/timers. Its restraint is called the ceiling.
- **Droppy** bets on breadth via 55+ optional *Droplets* (extensions) around a File Tray / clipboard / Now Playing core.
- **Boring Notch** is the free starting point (GPL), **Atoll** the system-stats specialist, **NotchNook** the veteran, **DynamicLake Pro** the broadest legacy option.
- Their feature matrix: file shelf, AirDrop, share links, clipboard, now playing, lyrics, visualizer, up next, notifications, lock-screen activities, battery alerts.

### What we took from it

- Stay closer to **Alcove's restraint** than to Droppy's breadth: our two activities (Today, Now Playing) are enough for now.
- The credible next additions after this pass are **lyrics**, a **real visualiser** and **Up Next** in the player — not another 40 features.
- Later: calendar next-event + battery/charging as light live activities (already in [FEATURES.md](FEATURES.md)).

## Concrete changes made from this reference pass

- Compact while playing: 18 pt rounded album-art tile on the left, count, waveform on the right (MacNotch-style).
- Subtle Liquid Glass rim (white top highlight fading to bottom) on the expanded island.
- Added `docs/screenshots/perch/today-nowplaying-chip.png` showing the glass “Now Playing” chip and the system-accent count.
- No new modules or settings were added.
