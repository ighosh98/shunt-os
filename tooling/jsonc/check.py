#!/usr/bin/env python3
"""Zero-dependency deterministic Google JSON / JSONC Style Guide checker.

Validates JSON/JSONC syntax, 2-space indentation (no tabs), and Google JSON
Style Guide property naming (`camelCase` property names), exempting well-known
tool configuration files whose keys are fixed by external schemas.
"""

from __future__ import annotations

import argparse
import json
import os
import re
from typing import Any

CAMEL_CASE_RE = re.compile(r"^[a-z][a-zA-Z0-9]*$")
SCHEMA_CONFIG_FILENAMES = {
    "hooks.json",
    "package.json",
    "package-lock.json",
    "tsconfig.json",
    "tsconfig-google.json",
    "biome.json",
    ".prettierrc.json",
    ".eslintrc.json",
    ".markdownlint.json",
    "mcp_config.json",
    ".mcp.json",
}


def strip_jsonc_comments(text: str) -> str:
    """Strip // and /* */ comments outside JSON strings, preserving lines."""
    out: list[str] = []
    i = 0
    n = len(text)
    in_str = False
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
        elif ch == '"':
            in_str = True
            out.append(ch)
            i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                if text[i] == "\n":
                    out.append("\n")
                i += 1
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def collect_bad_keys(obj: Any, bad: list[str]) -> None:
    """Append non-camelCase JSON object keys to `bad` recursively."""
    if isinstance(obj, dict):
        for key, val in obj.items():
            if not key.startswith("$") and not CAMEL_CASE_RE.match(key):
                bad.append(key)
            collect_bad_keys(val, bad)
    elif isinstance(obj, list):
        for item in obj:
            collect_bad_keys(item, bad)


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a JSON/JSONC file and return `(line, rule, message)` tuples."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read()

    base = os.path.basename(path)
    is_jsonc = base.lower().endswith(".jsonc")
    issues: list[tuple[int, str, str]] = []

    for idx, line in enumerate(raw.splitlines(), start=1):
        if "\t" in line:
            issues.append(
                (idx, "json-tabs", "Indent JSON with 2 spaces, never tabs.")
            )

    parse_input = strip_jsonc_comments(raw) if is_jsonc else raw
    try:
        parsed = json.loads(parse_input)
    except json.JSONDecodeError as exc:
        issues.append((exc.lineno, "json-syntax", f"Invalid JSON: {exc.msg}"))
        return issues

    if do_fix and not is_jsonc:
        formatted = json.dumps(parsed, indent=2, ensure_ascii=False) + "\n"
        if formatted != raw:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(formatted)

    if base not in SCHEMA_CONFIG_FILENAMES:
        bad_keys: list[str] = []
        collect_bad_keys(parsed, bad_keys)
        for key in dict.fromkeys(bad_keys):
            line_no = 1
            needle = f'"{key}"'
            for idx, line in enumerate(raw.splitlines(), start=1):
                if needle in line:
                    line_no = idx
                    break
            msg = (
                f"Property `{key}` should use camelCase "
                "(Google JSON Style Guide)."
            )
            issues.append((line_no, "json-property-name", msg))

    return issues


def main() -> int:
    """Run deterministic Google JSON/JSONC Style checks on CLI file paths."""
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
