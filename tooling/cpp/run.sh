#!/bin/bash
# Deterministic Google C++ / Objective-C runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v clang-format >/dev/null 2>&1; then
  style_arg="--style=file:${DIR}/.clang-format"
  if [[ "${fix}" -eq 1 ]]; then
    clang-format -i "${style_arg}" "$@" || status=1
  else
    cf_sed='s/^\([^:]*:[0-9]*\):[0-9]*: [a-z]*: \(.*\)/'
    cf_sed+='- `\1` — **[deterministic:clang-format]** \2/'
    out=$(clang-format --dry-run --Werror "${style_arg}" "$@" 2>&1) || {
      printf '%s\n' "${out}" \
        | grep -E '^[^:]+:[0-9]+:[0-9]+:' \
        | sed "${cf_sed}"
      status=1
    }
  fi
fi

if command -v cpplint >/dev/null 2>&1; then
  cl_sed='s/^\([^:]*:[0-9]*\):  *\(.*\)  *\[\([^]]*\)\] \[[0-9]\]/'
  cl_sed+='- `\1` — **[deterministic:cpplint\/\3]** \2/'
  out=$(cpplint --quiet "$@" 2>&1) || {
    printf '%s\n' "${out}" | grep -E '^[^:]+:[0-9]+:' | sed "${cl_sed}"
    status=1
  }
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
