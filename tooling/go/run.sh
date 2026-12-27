#!/bin/bash
# Deterministic Google Go Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v gofmt >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    gofmt -w "$@" || status=1
  else
    out=$(gofmt -l "$@" 2>&1)
    if [[ -n "${out}" ]]; then
      gf_sed='s/^\(.*\)/- `\1:1` — **[deterministic:gofmt]** '
      gf_sed+='File is not gofmt-formatted/'
      printf '%s\n' "${out}" | sed "${gf_sed}"
      status=1
    fi
  fi
fi

if command -v staticcheck >/dev/null 2>&1; then
  sc_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \(.*\)/'
  sc_sed+='- `\1` — **[deterministic:staticcheck]** \2/'
  out=$(staticcheck "$@" 2>&1) || {
    printf '%s\n' "${out}" | grep -E '^[^:]+:[0-9]+:[0-9]+:' | sed "${sc_sed}"
    status=1
  }
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
