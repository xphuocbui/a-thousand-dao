#!/usr/bin/env bash
# Thin wrapper for tools/run-tests-balanced.py (boot-aware LPT load-balanced GdUnit4 runner).
# Examples:
#   tools/run-tests-balanced.sh tests/unit/core tests/unit/random
#   tools/run-tests-balanced.sh --all --jobs 10
#   tools/run-tests-balanced.sh --all --jobs 10 --plan
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${PYTHON:-python}"
if ! command -v "$PY" >/dev/null 2>&1; then
  PY="python3"
fi
exec "$PY" -I "$ROOT/tools/run-tests-balanced.py" "$@"
