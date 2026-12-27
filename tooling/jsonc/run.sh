#!/bin/bash
# Deterministic Google JSON / JSONC Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@"
else
  python3 "${DIR}/check.py" "$@"
fi
