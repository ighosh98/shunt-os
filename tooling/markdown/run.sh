#!/bin/bash
# Deterministic Google Markdown Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if [[ "${fix}" -eq 1 ]] && command -v mdformat >/dev/null 2>&1; then
  mdformat --wrap 80 "$@" || status=1
fi

if command -v markdownlint >/dev/null 2>&1; then
  ml_sed='s/^\([^:]*:[0-9]*\)\(:[0-9]*\)\{0,1\} \([^ ]*\) \(.*\)/'
  ml_sed+='- `\1` — **[deterministic:markdownlint\/\3]** \4/'
  if [[ "${fix}" -eq 1 ]]; then
    out=$(markdownlint --fix -c "${DIR}/.markdownlint.json" "$@" 2>&1) || {
      printf '%s\n' "${out}" | sed "${ml_sed}"
      status=1
    }
  else
    out=$(markdownlint -c "${DIR}/.markdownlint.json" "$@" 2>&1) || {
      printf '%s\n' "${out}" | sed "${ml_sed}"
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
