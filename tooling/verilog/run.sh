#!/bin/bash
# Deterministic Google Verilog Style runner (Verible + structural check).

set -u
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if [[ "${fix}" -eq 1 ]] \
  && command -v verible-verilog-format >/dev/null 2>&1; then
  verible-verilog-format --inplace "$@" || status=1
fi

if command -v verible-verilog-lint >/dev/null 2>&1; then
  vb_sed='s/^\([^:]*:[0-9]*\):[0-9]*: \(.*\)/'
  vb_sed+='- `\1` — **[deterministic:verible]** \2/'
  out=$(verible-verilog-lint "$@" 2>&1) || {
    printf '%s\n' "${out}" | grep -E '^[^:]+:[0-9]+:[0-9]+:' | sed "${vb_sed}"
    status=1
  }
fi

python3 - "${fix}" "$@" <<'PY' || status=1
import sys

do_fix = sys.argv[1] == "1"
rc = 0
for path in sys.argv[2:]:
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
                f"- `{path}:{idx}` — **[deterministic:verilog-tabs]** "
                "Use 2 spaces for indentation, never tabs."
            )
            rc = 1
        if len(line) > 100:
            print(
                f"- `{path}:{idx}` — **[deterministic:verilog-line-length]** "
                f"Line exceeds 100 characters ({len(line)} > 100)."
            )
            rc = 1
raise SystemExit(rc)
PY

exit "${status}"
