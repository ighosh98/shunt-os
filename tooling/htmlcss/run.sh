#!/bin/bash
# Deterministic Google HTML/CSS Style runner.

set -u
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v prettier >/dev/null 2>&1; then
  if [[ "${fix}" -eq 1 ]]; then
    prettier --write --tab-width 2 --use-tabs false "$@" >/dev/null \
      || status=1
  else
    pr_sed='s/^\[warn\] \(.*\)/- `\1:1` — **[deterministic:prettier]** '
    pr_sed+='File does not match 2-space HTML\/CSS formatting/'
    out=$(prettier --check --tab-width 2 --use-tabs false "$@" 2>&1) || {
      printf '%s\n' "${out}" \
        | grep '^\[warn\] ' \
        | grep -v 'Code style issues' \
        | sed "${pr_sed}"
      status=1
    }
  fi
fi

python3 - "${fix}" "$@" <<'PY' || status=1
import re
import sys

do_fix = sys.argv[1] == "1"
UPPER_TAG_RE = re.compile(r"</?[A-Z][A-Za-z0-9]*\b")
rc = 0
for path in sys.argv[2:]:
    raw = open(path, encoding="utf-8", errors="replace").read()
    if do_fix:
        lines = [line.rstrip(" \t") for line in raw.splitlines()]
        cleaned = "\n".join(lines) + ("\n" if raw else "")
        if cleaned != raw:
            open(path, "w", encoding="utf-8").write(cleaned)
            raw = cleaned
    is_html = path.lower().endswith((".html", ".htm"))
    for idx, line in enumerate(raw.splitlines(), 1):
        if "\t" in line:
            print(
                f"- `{path}:{idx}` — **[deterministic:htmlcss-tabs]** "
                "Indent with 2 spaces, never tabs."
            )
            rc = 1
        if is_html and "<!DOCTYPE" not in line and UPPER_TAG_RE.search(line):
            print(
                f"- `{path}:{idx}` — **[deterministic:html-lowercase]** "
                "Use lowercase HTML element names."
            )
            rc = 1
raise SystemExit(rc)
PY

exit "${status}"
