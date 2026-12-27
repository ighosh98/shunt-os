#!/usr/bin/env python3
"""Zero-dependency deterministic Google Rust Style Guide structural checker."""

from __future__ import annotations

import argparse
import re

UNWRAP_RE = re.compile(r"\.unwrap\(\s*\)")


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Rust file and return `(line, rule, message)` tuples."""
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
    in_tests = False

    for idx, line in enumerate(raw.splitlines(), start=1):
        if "\t" in line:
            issues.append((idx, "rs-tabs", "Indent with 4 spaces, never tabs."))
        stripped = line.strip()
        if stripped.startswith("#[cfg(test)]"):
            in_tests = True
        if (
            not in_tests
            and not stripped.startswith("//")
            and UNWRAP_RE.search(line)
        ):
            msg = (
                "Avoid `.unwrap()` in non-test code; propagate errors with "
                "`?` or use `.expect(\"reason\")`."
            )
            issues.append((idx, "rs-unwrap", msg))
        is_url = "http://" in line or "https://" in line
        if len(line) > 100 and not is_url:
            msg = f"Line exceeds 100 characters ({len(line)} > 100)."
            issues.append((idx, "rs-line-length", msg))

    return issues


def main() -> int:
    """Run deterministic Google Rust Style checks on CLI file paths."""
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
