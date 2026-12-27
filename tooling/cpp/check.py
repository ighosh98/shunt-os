#!/usr/bin/env python3
"""Zero-dependency cpplint-inspired deterministic Google C++/Obj-C checker."""

from __future__ import annotations

import argparse
import os
import re

USING_NS_STD_RE = re.compile(r"^\s*using\s+namespace\s+std\s*;")
HEADER_EXTS = {".h", ".hpp", ".hh", ".hxx"}


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a C/C++/Obj-C file and return `(line, rule, message)` tuples."""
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
    lines = raw.splitlines()
    _, ext = os.path.splitext(path)

    if ext.lower() in HEADER_EXTS:
        has_guard = any(
            line.strip().startswith(("#ifndef ", "#pragma once"))
            for line in lines
        )
        if not has_guard:
            msg = (
                "Header file is missing `#ifndef ... #define ... #endif` "
                "header guard."
            )
            issues.append((1, "cpp-header-guard", msg))

    for idx, line in enumerate(lines, start=1):
        if "\t" in line:
            msg = "Use spaces only (2 spaces per indent), never tabs."
            issues.append((idx, "cpp-tabs", msg))
        if USING_NS_STD_RE.match(line):
            msg = "Do not use `using namespace std;` (pollutes namespace)."
            issues.append((idx, "cpp-using-namespace", msg))
        is_url = "http://" in line or "https://" in line
        is_include = line.lstrip().startswith("#include")
        if len(line) > 80 and not is_url and not is_include:
            msg = f"Line exceeds 80 characters ({len(line)} > 80)."
            issues.append((idx, "cpp-line-length", msg))

    return issues


def main() -> int:
    """Run deterministic Google C++ Style checks on CLI file paths."""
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
