#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PERCH_DATA_DIR="$ROOT/PerchData"
mkdir -p "$PERCH_DATA_DIR"
exec "$ROOT/build/Perch.app/Contents/MacOS/Perch"
