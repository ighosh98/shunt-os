#!/bin/bash
# Deterministic Google Python Style runner.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v pyink >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    pyink --line-length 80 --pyink-indentation 4 "$@" >/dev/null || status=1
  else
    pyink --check --quiet --line-length 80 --pyink-indentation 4 "$@" 2>&1 \
      | sed 's/^/- **[deterministic:pyink]** /'
    [[ "${PIPESTATUS[0]}" -eq 0 ]] || status=1
  fi
elif command -v ruff >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    ruff format --config "${DIR}/ruff.toml" "$@" >/dev/null || status=1
    ruff check --fix --config "${DIR}/ruff.toml" "$@" >/dev/null 2>&1 || true
  fi
fi

if command -v ruff >/dev/null 2>&1; then
  ruff_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \([A-Z0-9]*\) \(.*\)/'
  ruff_sed+='- `\1` — **[deterministic:ruff\/\2]** \3/'
  out=$(ruff check --output-format concise --config "${DIR}/ruff.toml" "$@" \
    2>&1) || {
    printf '%s\n' "${out}" \
      | grep -v '^Found [0-9]' \
      | grep -v '^\[\*\]' \
      | sed "/^$/d; ${ruff_sed}"
    status=1
  }
elif command -v pylint >/dev/null 2>&1; then
  tpl='- `{path}:{line}` — **[deterministic:pylint/{msg_id}]** {msg} ({symbol})'
  out=$(pylint --rcfile="${DIR}/pylintrc" --score=n --msg-template="${tpl}" \
    "$@" 2>/dev/null) || {
    printf '%s\n' "${out}" | grep '^- `' || true
    status=1
  }
fi

if [[ "${fix}" -eq 1 ]]; then
  python3 "${DIR}/check.py" --fix "$@" || status=1
else
  python3 "${DIR}/check.py" "$@" || status=1
fi

exit "${status}"
