#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LIVEDOC_DATA_DIR="$ROOT/LiveDocData"
mkdir -p "$LIVEDOC_DATA_DIR"
exec "$ROOT/build/LiveDoc.app/Contents/MacOS/LiveDoc"
