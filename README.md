# LiveDoc

**A dynamic-island-style living document for the MacBook notch** — working title, research stage.

## Read this first

- **[docs/PLAN.md](docs/PLAN.md)** — the research + build plan: landscape, product definition, technical recipe, roadmap, risks, sources.
- **[docs/DECISIONS.md](docs/DECISIONS.md)** — the seven open decisions (with my recommended defaults).
- **[docs/island-concept.png](docs/island-concept.png)** — concept frame of the compact and expanded states.

## Priority

**Motion is the product.** The island is one continuous black shape that morphs out of the notch with interruptible Apple-style springs. It gets its own spec, acceptance tests and the first two days of the schedule — see the motion contract in [docs/PLAN.md](docs/PLAN.md).

## In one paragraph

One plain Markdown file is the source of truth. The notch shows its pulse at a glance (progress, the current task, a focus timer). Hover or click expands the black shape into a small editable page: tick a checkbox, add a line, start a 25:00 focus session — from any app, without switching.

## Facts measured on this Mac (2026-12-16)

| | |
|---|---|
| OS / Xcode | macOS 27.3 · Xcode 27.2 · Apple M4 · arm64 |
| Built-in display | 3024×1964 px at 2× (1800×1169 pt) |
| Notch | **220 × 38 pt**, centered (safeAreaInsets.top 38; aux areas 790 pt each side) |

## Status

No app code yet — by design. Next step is the Phase 0 spike after the decisions in [docs/DECISIONS.md](docs/DECISIONS.md) are answered. Default if you say "go": macOS 15.6+, a Markdown file you choose, editable island, personal-use first, ActivityKit deferred.
