#!/bin/bash
# Deterministic Google Shell Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

for f in "$@"; do
  syn_sed='s/^\([^:]*\): line \([0-9]*\): \(.*\)/'
  syn_sed+='- `\1:\2` — **[deterministic:bash-syntax]** \3/'
  err=$(bash -n "${f}" 2>&1) || {
    printf '%s\n' "${err}" | sed "${syn_sed}"
    status=1
  }
done

if command -v shfmt >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    shfmt -i 2 -ci -bn -w "$@" || status=1
  else
    out=$(shfmt -i 2 -ci -bn -l "$@" 2>&1)
    if [[ -n "${out}" ]]; then
      sf_sed='s/^\(.*\)/- `\1:1` — **[deterministic:shfmt]** '
      sf_sed+='File does not match Google Shell formatting (shfmt -i 2 -ci)/'
      printf '%s\n' "${out}" | sed "${sf_sed}"
      status=1
    fi
  fi
fi

if command -v shellcheck >/dev/null 2>&1; then
  sc_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \([a-z]*\): \(.*\) \[\(SC[0-9]*\)\]/'
  sc_sed+='- `\1` — **[deterministic:shellcheck\/\4]** (\2) \3/'
  out=$(shellcheck -f gcc "$@" 2>&1) || {
    printf '%s\n' "${out}" | sed "${sc_sed}"
    status=1
  }
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
