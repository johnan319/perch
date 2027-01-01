#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD=1
for arg in "$@"; do
  case "$arg" in
    --no-build) BUILD=0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

if [[ $BUILD -eq 1 ]]; then
  ./scripts/build-app.sh --disable-sandbox >/dev/null
fi

APP_SRC="$ROOT/build/Perch.app"
if [[ ! -d "$APP_SRC" ]]; then
  echo "Missing $APP_SRC — run ./scripts/build-app.sh first." >&2
  exit 1
fi

REQ="$(codesign -d -r- "$APP_SRC" 2>&1 || true)"
if [[ "$REQ" != *'designated => identifier "local.perch.prototype"'* ]]; then
  echo "FAIL: app build does not use the stable designated requirement" >&2
  echo "$REQ" >&2
  exit 1
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/perch-e2e.XXXXXX")"
SERVER_PID=""
cleanup() {
  if [[ -n "$SERVER_PID" ]]; then kill "$SERVER_PID" 2>/dev/null || true; fi
  pkill -f "$TMP/PerchE2E.app/Contents/MacOS/Perch" 2>/dev/null || true
  if [[ "${PERCH_E2E_KEEP:-0}" == "1" ]]; then
    echo "E2E artifacts kept at $TMP"
  else
    rm -rf "$TMP"
  fi
}
trap cleanup EXIT

# Run an isolated copy with its own bundle id so the user's Perch app and
# preferences are never touched by E2E runs.
APP="$TMP/PerchE2E.app"
ditto "$APP_SRC" "$APP"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.perch.e2e' "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1

PROBE="$TMP/perch-probe"
swiftc "$ROOT/Tests/E2E/Probe.swift" -o "$PROBE" -framework AppKit -framework CoreGraphics

DISPLAY_SIZE="$("$PROBE" display)"
read -r SW SH <<< "$DISPLAY_SIZE"
if [[ -z "${SW:-}" || "${SW:-0}" -le 0 ]]; then
  echo "SKIP: no active display session for E2E tests"
  exit 0
fi
echo "E2E display: ${SW}x${SH}"

DATA="$TMP/data"
mkdir -p "$DATA"
cat > "$DATA/Today.md" <<'MD'
# E2E Day

- [ ] Write e2e tests !now
- [ ] Ship it
- [x] Done already
MD

launch() {
  local log="$1"; shift
  rm -f "$log"
  env PERCH_DATA_DIR="$DATA" PERCH_LOG="$log" "$@" "$APP/Contents/MacOS/Perch" >/dev/null 2>&1 &
  local pid=$!
  for i in {1..80}; do
    if kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 0.1
  done
  kill -0 "$pid" 2>/dev/null || { echo "FAIL: app did not launch" >&2; exit 1; }
  echo "$pid"
}

wait_for_log() {
  local log="$1" pattern="$2" timeout="${3:-8}"
  local tries=$(( timeout * 10 ))
  for i in $(seq 1 $tries); do
    if grep -qE "$pattern" "$log" 2>/dev/null; then return 0; fi
    sleep 0.1
  done
  echo "FAIL: waited ${timeout}s for /$pattern/ in $log" >&2
  [[ -f "$log" ]] && tail -40 "$log" >&2
  return 1
}

stop_app() {
  local pid="$1"
  kill "$pid" 2>/dev/null || true
  for i in {1..30}; do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.1
  done
  kill -9 "$pid" 2>/dev/null || true
}

echo "== e2e: launch, document load, window =="
LOG="$TMP/launch.log"
PID="$(launch "$LOG" PERCH_STATE=expanded)"
wait_for_log "$LOG" 'presentation dormant -> expanded'
grep -q "opening demo doc at $DATA/Today.md" "$LOG" || {
  echo "FAIL: data-dir document was not loaded" >&2
  tail -20 "$LOG" >&2
  exit 1
}
sleep 0.3
WINDOW="$("$PROBE" window "$PID" || true)"
if [[ -z "$WINDOW" ]]; then
  echo "FAIL: no on-screen window for pid $PID" >&2
  exit 1
fi
read -r WX WY WW WH <<< "$WINDOW"
if [[ "$WW" != "600" || "$WH" != "400" ]]; then
  echo "FAIL: unexpected window bounds $WINDOW" >&2
  exit 1
fi
echo "window ok: $WINDOW"
stop_app "$PID"

echo "== e2e: hover expand/collapse =="
LOG="$TMP/hover.log"
PID="$(launch "$LOG")"
wait_for_log "$LOG" 'hotkey register'
"$PROBE" move $((SW / 2)) 19
wait_for_log "$LOG" 'hover enter -> expand'
wait_for_log "$LOG" 'presentation .* -> expanded'
"$PROBE" move $((SW / 4)) $((SH / 2))
wait_for_log "$LOG" 'hover leave -> collapse'
wait_for_log "$LOG" 'presentation expanded -> (compact|dormant)'
echo "hover flow ok"
stop_app "$PID"

echo "== e2e: focus timer completion =="
LOG="$TMP/timer.log"
PID="$(launch "$LOG" PERCH_STATE=autofocus PERCH_FOCUS_SECONDS=1)"
wait_for_log "$LOG" 'timerDidFinish state text=Focus complete presentation=expanded' 8
echo "timer completion ok"
stop_app "$PID"

echo "== e2e: update detection from feed =="
PORT="$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
)"
FEED="$TMP/feed"
mkdir -p "$FEED"
python3 - "$PORT" "$FEED/release.json" <<'PY'
import json, sys
port, path = sys.argv[1], sys.argv[2]
base = f"http://127.0.0.1:{port}"
release = {
    "tag_name": "v9.9.9",
    "name": "Perch 9.9.9",
    "body": "E2E synthetic update",
    "html_url": "https://example.invalid/releases/v9.9.9",
    "draft": False,
    "prerelease": False,
    "assets": [
        {"name": "Perch-9.9.9.dmg", "browser_download_url": base + "/Perch-9.9.9.dmg", "size": 1},
        {"name": "Perch-9.9.9.dmg.sha256", "browser_download_url": base + "/Perch-9.9.9.dmg.sha256", "size": 1},
    ],
}
open(path, "w").write(json.dumps(release))
PY
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$FEED" >"$TMP/http.log" 2>&1 &
SERVER_PID=$!
sleep 0.4
LOG="$TMP/update.log"
PID="$(launch "$LOG" PERCH_UPDATE_FEED_URL="http://127.0.0.1:$PORT/release.json" PERCH_UPDATE_CHECK_DELAY=0.2)"
wait_for_log "$LOG" 'update check available 9\.9\.9' 8
wait_for_log "$LOG" 'presentation .* -> expanded'
echo "update detection ok"
stop_app "$PID"
kill "$SERVER_PID" 2>/dev/null || true
SERVER_PID=""

echo "== e2e: seeded feature smoke =="
LOG="$TMP/seeded.log"
PID="$(launch "$LOG" PERCH_STATE=expanded PERCH_FAKE_CALENDAR=page PERCH_FAKE_NOWPLAYING=1 PERCH_FAKE_BATTERY=plugged)"
wait_for_log "$LOG" 'presentation dormant -> expanded'
sleep 0.4
if ! kill -0 "$PID" 2>/dev/null; then
  echo "FAIL: app exited during seeded feature smoke" >&2
  exit 1
fi
WINDOW="$("$PROBE" window "$PID" || true)"
if [[ -z "$WINDOW" ]]; then
  echo "FAIL: seeded feature window missing" >&2
  exit 1
fi
echo "seeded smoke ok"
stop_app "$PID"

echo "ALL E2E SCENARIOS PASSED"
