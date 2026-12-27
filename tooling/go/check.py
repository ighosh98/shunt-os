#!/usr/bin/env python3
"""Zero-dependency deterministic Google Go Style Guide structural checker."""

from __future__ import annotations

import argparse
import re

PACKAGE_RE = re.compile(r"^\s*package\s+([A-Za-z_][A-Za-z0-9_]*)")
FUNC_RE = re.compile(
    r"^\s*func\s+(?:\([^)]+\)\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*\("
)


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Go file and return `(line, rule, message)` tuples."""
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
    is_test = path.endswith("_test.go")

    for idx, line in enumerate(raw.splitlines(), start=1):
        pkg_match = PACKAGE_RE.match(line)
        if pkg_match:
            pkg = pkg_match.group(1)
            has_bad_under = "_" in pkg and not pkg.endswith("_test")
            if has_bad_under or any(ch.isupper() for ch in pkg):
                msg = (
                    f"Go package `{pkg}` must be lowercase without "
                    "underscores."
                )
                issues.append((idx, "go-package-name", msg))

        func_match = FUNC_RE.match(line)
        if func_match and not is_test:
            fn = func_match.group(1)
            if "_" in fn:
                msg = (
                    f"Function `{fn}` uses underscores; Google Go Style "
                    "requires MixedCaps/mixedCaps."
                )
                issues.append((idx, "go-mixed-caps", msg))

    return issues


def main() -> int:
    """Run deterministic Google Go Style checks on CLI file paths."""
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
