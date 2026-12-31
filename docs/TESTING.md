# Testing Perch

Perch uses three layers: fast unit tests, multi-component integration tests, and live-app E2E scenarios.

## Commands

| Command | What it runs |
|---|---|
| `./scripts/test-unit.sh` | Unit test target (`Tests/PerchTests`) |
| `./scripts/test-integration.sh` | Integration test target (`Tests/PerchIntegrationTests`) |
| `swift test` | Both XCTest targets (unit + integration) |
| `./scripts/test-e2e.sh` | Live-app E2E scenarios against an isolated build copy |
| `./scripts/test-all.sh` | Unit + integration + E2E |
| `./scripts/test-e2e.sh --no-build` | E2E using the existing `build/Perch.app` |

## Unit tests (`Tests/PerchTests`)

Pure logic with no real filesystem, network, or UI dependencies:

- `DocumentParserTests` — Markdown titles, checklist syntax, CRLF, mixed bullets, fallbacks
- `DocumentStoreTests` — source-range mutations, undo/redo, external-edit refusal
- `IslandShapeTests` — custom notch silhouette path bounds
- `NowPlayingTests` — adapter JSON parsing, elapsed-time math, transport support, artwork preservation
- `UpdateControllerTests` — GitHub release JSON/asset parsing, checksum parsing, numeric version comparison
- `FocusTimerTests` — focus-length labels
- `HotKeyChoiceTests` — shortcut presets and modifiers
- `BatteryNoticeTests` — charging, battery, and plugged-in copy
- `CalendarEventTests` — countdown, next-event selection, all-day formatting

## Integration tests (`Tests/PerchIntegrationTests`)

Real components wired together, with temporary files and deterministic mocks:

- `DocumentWorkflowIntegrationTests` — file-backed add/toggle/edit/delete/undo flow across `DocumentStore` instances, `DirectoryWatcher` reloads, stale-edit conflict and retry
- `FocusTimerPersistenceTests` — timer phase/deadline/length persistence across instances, clamping, completion callback
- `UpdateFlowIntegrationTests` — `UpdateController` against a `URLProtocol` mock: available/up-to-date, manual/automatic error handling, download + SHA-256 mismatch failure
- `AppModelIntegrationTests` — `AppModel` with a real document file: configured focus length → compact presentation, quick capture → add-task on disk, battery transient lane
- `TestSupport.swift` — temp directory/document helpers, polling assertion helper, mock URL protocol

## E2E tests (`Tests/E2E`, `scripts/test-e2e.sh`)

E2E runs the real `build/Perch.app` copied to a temp directory with bundle id `local.perch.e2e`, so the user's app/preferences are untouched. `Tests/E2E/Probe.swift` is compiled at runtime and provides display size, on-screen window bounds, mouse move, and click helpers.

Scenarios:

1. **Launch, document load, window** — expanded debug state, data-dir document loaded, 600×400 on-screen panel
2. **Hover expand/collapse** — synthetic mouse at the notch expands; moving away collapses
3. **Focus completion** — short timer runs to completion and expands the completion card
4. **Update detection** — local HTTP feed serves a synthetic newer release; app logs available update and presents the card
5. **Seeded feature smoke** — calendar page, fake now playing, and fake battery preview launch and stay alive

Requirements for E2E: a logged-in macOS desktop session and Accessibility permission for the terminal running the script (for synthetic mouse events). GitHub-hosted CI has no desktop session, so CI runs unit + integration (`swift test`) and builds the app; run E2E locally before releases.

Useful E2E/debug environment variables:

- `PERCH_DATA_DIR` — use a temporary document directory
- `PERCH_LOG` — append-only debug log used for assertions
- `PERCH_STATE=expanded|compact|edit|autofocus`
- `PERCH_FOCUS_SECONDS` — short timer for completion tests
- `PERCH_FAKE_CALENDAR`, `PERCH_FAKE_NOWPLAYING`, `PERCH_FAKE_ARTWORK`, `PERCH_FAKE_BATTERY`, `PERCH_FAKE_LOCKED`
- `PERCH_UPDATE_FEED_URL`, `PERCH_UPDATE_CHECK_DELAY` — local update-feed override

Set `PERCH_E2E_KEEP=1` to keep the temp directory, logs, and probe after an E2E run.
