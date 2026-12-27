#!/bin/bash
# Deterministic Google XML Style runner (uses xmllint + Python xml.etree).

set -u
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

for f in "$@"; do
  if command -v xmllint >/dev/null 2>&1; then
    xl_sed='s/^\([^:]*:[0-9]*\): \(.*\)/'
    xl_sed+='- `\1` — **[deterministic:xmllint]** \2/'
    err=$(xmllint --noout "${f}" 2>&1) || {
      printf '%s\n' "${err}" | grep -E '^[^:]+:[0-9]+:' | sed "${xl_sed}"
      status=1
      continue
    }
    if [[ "${fix}" -eq 1 ]]; then
      XMLLINT_INDENT="  " xmllint --format "${f}" -o "${f}.tmp" \
        && mv "${f}.tmp" "${f}"
    fi
  fi

  python3 - "${f}" <<'PY' || status=1
import sys
import xml.etree.ElementTree as ET

path = sys.argv[1]
raw = open(path, encoding="utf-8", errors="replace").read()
rc = 0
for idx, line in enumerate(raw.splitlines(), 1):
    if "\t" in line:
        print(
            f"- `{path}:{idx}` — **[deterministic:xml-tabs]** "
            "Indent XML with 2 spaces, never tabs."
        )
        rc = 1
try:
    ET.fromstring(raw)
except ET.ParseError as exc:
    ln, _ = exc.position
    print(f"- `{path}:{ln}` — **[deterministic:xml-syntax]** {exc}")
    rc = 1
raise SystemExit(rc)
PY
done

exit "${status}"
