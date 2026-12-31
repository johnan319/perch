#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

./scripts/test-unit.sh
./scripts/test-integration.sh
if [[ "${1:-}" == "--no-e2e" ]]; then
  echo "Skipping E2E (--no-e2e)"
else
  ./scripts/test-e2e.sh
fi
