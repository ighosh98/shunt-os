#!/bin/bash
# Deterministic Google C# Style runner.

set -u
fix=0
if [[ "${1:-}" == "--fix" ]]; then
  fix=1
  shift
fi

status=0

if command -v dotnet >/dev/null 2>&1; then
  for f in "$@"; do
    if [[ "${fix}" -eq 1 ]]; then
      dotnet format --include "${f}" >/dev/null 2>&1 || true
    fi
  done
fi

python3 - "${fix}" "$@" <<'PY' || status=1
import re
import sys

do_fix = sys.argv[1] == "1"
CLASS_RE = re.compile(r"\b(?:class|struct|interface|enum)\s+([A-Za-z_]\w*)")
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
                f"- `{path}:{idx}` — **[deterministic:cs-tabs]** "
                "Use 4 spaces for indentation, never tabs."
            )
            rc = 1
        is_url = "http://" in line or "https://" in line
        if len(line) > 100 and not is_url:
            print(
                f"- `{path}:{idx}` — **[deterministic:cs-line-length]** "
                f"Line exceeds 100 characters ({len(line)} > 100)."
            )
            rc = 1
        match = CLASS_RE.search(line)
        if match and not match.group(1)[0].isupper():
            print(
                f"- `{path}:{idx}` — **[deterministic:cs-pascal-case]** "
                f"Type `{match.group(1)}` must use PascalCase."
            )
            rc = 1
raise SystemExit(rc)
PY

exit "${status}"
