#!/bin/bash
# Deterministic Google Java Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v google-java-format >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    google-java-format --replace "$@" || status=1
  else
    gj_sed='s/^\(.*\)/- `\1:1` — **[deterministic:google-java-format]** '
    gj_sed+='File does not match Google Java formatting/'
    out=$(google-java-format --dry-run --set-exit-if-changed "$@" 2>&1) || {
      printf '%s\n' "${out}" | sed "${gj_sed}"
      status=1
    }
  fi
fi

if command -v checkstyle >/dev/null 2>&1; then
  cs_sed='s/^\[[A-Z]*\] \([^:]*:[0-9]*\):[0-9]*: \(.*\) \[\([^]]*\)\]/'
  cs_sed+='- `\1` — **[deterministic:checkstyle\/\3]** \2/'
  out=$(checkstyle -c /google_checks.xml "$@" 2>&1) || {
    printf '%s\n' "${out}" | grep -E '^\[(WARN|ERROR)\]' | sed "${cs_sed}"
    status=1
  }
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
