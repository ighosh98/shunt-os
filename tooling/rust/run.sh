#!/bin/bash
# Deterministic Google Rust Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v rustfmt >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    rustfmt --config-path "${DIR}/rustfmt.toml" "$@" || status=1
  else
    rf_sed='s/^\(.*\)/- `\1:1` — **[deterministic:rustfmt]** '
    rf_sed+='File is not rustfmt-formatted/'
    out=$(
      rustfmt --check --files-with-diff --config-path "${DIR}/rustfmt.toml" \
        "$@" 2>&1
    ) || {
      printf '%s\n' "${out}" | grep -v '^$' | sed "${rf_sed}"
      status=1
    }
  fi
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
