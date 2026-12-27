#!/usr/bin/env python3
"""Zero-dependency deterministic Google Shell Style Guide checker."""

from __future__ import annotations

import argparse
import re

FUNC_KW_RE = re.compile(
    r"^\s*function\s+[A-Za-z_][A-Za-z0-9_]*(?:\s*\(\s*\))?\s*\{?"
)
BACKTICK_RE = re.compile(r"(?<!\\)`[^`]+`")
STRING_OR_COMMENT_RE = re.compile(r"'[^']*'|#.*$")
HEREDOC_START_RE = re.compile(r"<<-?\s*['\"]?([A-Za-z_][A-Za-z0-9_]*)['\"]?")


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Shell script and return `(line, rule, message)` tuples."""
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
    if lines and not lines[0].startswith("#!"):
        msg = (
            "Scripts/libraries should start with a `#!/bin/bash` "
            "(or `#!/bin/sh`) shebang."
        )
        issues.append((1, "sh-shebang", msg))

    heredoc_delim: str | None = None

    for idx, line in enumerate(lines, start=1):
        if heredoc_delim is not None:
            if line.strip() == heredoc_delim:
                heredoc_delim = None
            continue

        if "\t" in line:
            issues.append((idx, "sh-tabs", "Indent with 2 spaces, never tabs."))

        stripped = line.strip()
        if stripped.startswith("#"):
            continue

        code = STRING_OR_COMMENT_RE.sub("", line)
        if FUNC_KW_RE.match(code):
            msg = (
                "Declare functions as `foo() {`, without the `function` "
                "keyword."
            )
            issues.append((idx, "sh-func-decl", msg))
        if BACKTICK_RE.search(code):
            msg = "Use `$(command)` instead of backticks `` `command` ``."
            issues.append((idx, "sh-backticks", msg))

        is_url = "http://" in line or "https://" in line
        if len(line) > 80 and not is_url:
            msg = f"Line exceeds 80 characters ({len(line)} > 80)."
            issues.append((idx, "sh-line-length", msg))

        hd_match = HEREDOC_START_RE.search(line)
        if hd_match:
            heredoc_delim = hd_match.group(1)

    return issues


def main() -> int:
    """Run deterministic Google Shell Style checks on CLI file paths."""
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
