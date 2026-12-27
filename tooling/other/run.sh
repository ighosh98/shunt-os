#!/bin/bash
# Deterministic runner for Haskell, Common Lisp, R, and Vimscript.
# Usage: run.sh <lang> [--fix] <file...>

set -u
lang="$1"
shift
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0
max_len=80

case "${lang}" in
  haskell)
    max_len=80
    if [[ "${fix}" -eq 1 ]] && command -v fourmolu >/dev/null 2>&1; then
      fourmolu -i "$@" || status=1
    fi
    if command -v hlint >/dev/null 2>&1; then
      hl_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \(.*\)/'
      hl_sed+='- `\1` — **[deterministic:hlint]** \2/'
      out=$(hlint --no-summary "$@" 2>&1) || {
        printf '%s\n' "${out}" \
          | grep -E '^[^:]+:[0-9]+:[0-9]+:' \
          | sed "${hl_sed}"
        status=1
      }
    fi
    ;;
  vimscript)
    max_len=80
    if command -v vint >/dev/null 2>&1; then
      vt_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \(.*\)/'
      vt_sed+='- `\1` — **[deterministic:vint]** \2/'
      out=$(vint "$@" 2>&1) || {
        printf '%s\n' "${out}" | sed "${vt_sed}"
        status=1
      }
    fi
    ;;
  lisp)
    max_len=100
    ;;
  r)
    max_len=80
    ;;
esac

python3 - "${lang}" "${max_len}" "${fix}" "$@" <<'PY' || status=1
import sys

lang = sys.argv[1]
max_len = int(sys.argv[2])
do_fix = sys.argv[3] == "1"
rc = 0
for path in sys.argv[4:]:
    raw = open(path, encoding="utf-8", errors="replace").read()
    if do_fix:
        lines = [line.rstrip(" \t") for line in raw.splitlines()]
        cleaned = "\n".join(lines) + ("\n" if raw else "")
        if cleaned != raw:
            open(path, "w", encoding="utf-8").write(cleaned)
            raw = cleaned
    for idx, line in enumerate(raw.splitlines(), 1):
        if "\t" in line:
            print(
                f"- `{path}:{idx}` — **[deterministic:{lang}-tabs]** "
                "Use spaces for indentation, never tabs."
            )
            rc = 1
        is_url = "http://" in line or "https://" in line
        if len(line) > max_len and not is_url:
            print(
                f"- `{path}:{idx}` — **[deterministic:{lang}-line-length]** "
                f"Line exceeds {max_len} characters ({len(line)} > {max_len})."
            )
            rc = 1
raise SystemExit(rc)
PY

exit "${status}"
