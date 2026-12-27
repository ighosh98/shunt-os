#!/usr/bin/env python3
"""Zero-dependency deterministic Google Java Style Guide structural checker."""

from __future__ import annotations

import argparse
import re

WILDCARD_IMPORT_RE = re.compile(
    r"^\s*import\s+(?:static\s+)?[A-Za-z0-9_.]+\.\*\s*;"
)
CLASS_DECL_RE = re.compile(
    r"\b(?:class|interface|enum|record)\s+([A-Za-z_$][A-Za-z0-9_$]*)"
)
UPPER_CAMEL_RE = re.compile(r"^[A-Z][a-zA-Z0-9]*$")


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Java file and return `(line, rule, message)` tuples."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read()

    if do_fix:
        cleaned = "\n".join(line.rstrip(" \t") for line in raw.splitlines())
        if raw.splitlines():
            cleaned += "\n"
        if cleaned != raw:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(cleaned)
            raw = cleaned

    issues: list[tuple[int, str, str]] = []
    for idx, line in enumerate(raw.splitlines(), start=1):
        if "\t" in line:
            msg = (
                "ASCII horizontal tab characters are forbidden (§2.3.1); "
                "use spaces."
            )
            issues.append((idx, "java-tabs", msg))
        if WILDCARD_IMPORT_RE.match(line):
            msg = "Wildcard imports (`import ...*;`) are forbidden (§3.3.1)."
            issues.append((idx, "java-wildcard-import", msg))
        stripped = line.strip()
        if not stripped.startswith(("//", "/*", "*")):
            cls_match = CLASS_DECL_RE.search(line)
            if cls_match and not UPPER_CAMEL_RE.match(cls_match.group(1)):
                name = cls_match.group(1)
                msg = f"Type `{name}` must use UpperCamelCase (§5.2.2)."
                issues.append((idx, "java-class-name", msg))
        is_url = "http://" in line or "https://" in line
        is_decl = stripped.startswith(("package ", "import "))
        if len(line) > 100 and not is_url and not is_decl:
            msg = f"Line exceeds 100 characters ({len(line)} > 100) (§4.4)."
            issues.append((idx, "java-line-length", msg))

    return issues


def main() -> int:
    """Run deterministic Google Java Style checks on CLI file paths."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--fix", action="store_true")
    parser.add_argument("files", nargs="+")
    args = parser.parse_args()

    rc = 0
    for path in args.files:
        for line, rule, msg in check_file(path, args.fix):
            print(f"- `{path}:{line}` — **[deterministic:{rule}]** {msg}")
            rc = 1
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
