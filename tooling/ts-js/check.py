#!/usr/bin/env python3
"""Zero-dependency deterministic Google TS/JS Style Guide checker."""

from __future__ import annotations

import argparse
import re

VAR_RE = re.compile(r"^\s*(?:export\s+)?var\s+[A-Za-z_$]")
NAMESPACE_RE = re.compile(r"^\s*(?:export\s+)?namespace\s+[A-Za-z_$]")
LOOSE_EQ_RE = re.compile(r"(?<![=!<>])(?:==|!=)(?!=)")
TS_IGNORE_RE = re.compile(r"@ts-ignore\b")
STRING_OR_COMMENT_RE = re.compile(
    r"//.*$|'(?:\\.|[^'\\])*'|\"(?:\\.|[^\"\\])*\"|`(?:\\.|[^`\\])*`"
)


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a TS/JS file and return `(line, rule, message)` tuples."""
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
    in_block_comment = False

    for idx, line in enumerate(raw.splitlines(), start=1):
        if "\t" in line:
            issues.append(
                (idx, "ts-tabs", "Use 2 spaces for indentation, never tabs.")
            )

        if TS_IGNORE_RE.search(line):
            msg = (
                "Do not use `@ts-ignore` "
                "(forbidden by Google TS Style Guide)."
            )
            issues.append((idx, "ts-ignore", msg))

        stripped = line.strip()
        if in_block_comment:
            if "*/" in stripped:
                in_block_comment = False
            continue
        if stripped.startswith("/*"):
            if "*/" not in stripped:
                in_block_comment = True
            continue
        if stripped.startswith("//"):
            continue

        code_only = STRING_OR_COMMENT_RE.sub("", line)
        if VAR_RE.match(code_only):
            msg = "Declare variables with `const` or `let`, never `var`."
            issues.append((idx, "ts-no-var", msg))
        if NAMESPACE_RE.match(code_only):
            msg = "Do not use TypeScript `namespace`; use ES modules instead."
            issues.append((idx, "ts-no-namespace", msg))
        if (
            LOOSE_EQ_RE.search(code_only)
            and "== null" not in line
            and "!= null" not in line
        ):
            msg = (
                "Use strict `===` / `!==` instead of `==` / `!=` "
                "(except `== null`)."
            )
            issues.append((idx, "ts-eqeqeq", msg))
        is_url = "http://" in line or "https://" in line
        is_import = stripped.startswith(("import ", "export "))
        if len(line) > 80 and not is_url and not is_import:
            msg = f"Line exceeds 80 characters ({len(line)} > 80)."
            issues.append((idx, "ts-line-length", msg))

    return issues


def main() -> int:
    """Run deterministic Google TS/JS Style checks on CLI file paths."""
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
