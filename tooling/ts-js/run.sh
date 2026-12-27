#!/bin/bash
# Deterministic Google TypeScript / JavaScript runner (aligned with google/gts).

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v biome >/dev/null 2>&1; then
  cfg="--config-path=${DIR}/biome.json"
  if [[ "${fix}" -eq 1 ]]; then
    biome check --write "${cfg}" "$@" >/dev/null 2>&1 || status=1
  else
    bm_sed='s/^::[^ ]* title=\([^,]*\),file=\([^,]*\),line=\([0-9]*\)'
    bm_sed+='[^:]*::\(.*\)/- `\2:\3` — **[deterministic:biome\/\1]** \4/'
    out=$(biome check --reporter=github "${cfg}" "$@" 2>&1) || {
      printf '%s\n' "${out}" | grep '^::' | sed "${bm_sed}"
      status=1
    }
  fi
elif command -v prettier >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    prettier --write --config "${DIR}/.prettierrc.json" "$@" >/dev/null \
      || status=1
  else
    pr_sed='s/^\[warn\] \(.*\)/- `\1:1` — **[deterministic:prettier\/gts]** '
    pr_sed+='File does not match Google (gts) formatting/'
    out=$(prettier --check --config "${DIR}/.prettierrc.json" "$@" 2>&1) || {
      printf '%s\n' "${out}" \
        | grep '^\[warn\] ' \
        | grep -v 'Code style issues' \
        | sed "${pr_sed}"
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
