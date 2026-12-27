#!/usr/bin/env python3
"""Zero-dependency deterministic Google Markdown Style Guide checker."""

from __future__ import annotations

import argparse
import re

FENCE_RE = re.compile(r"^(\s*)(`{3,}|~{3,})(.*)$")
SETEXT_RE = re.compile(r"^(={3,}|-{3,})\s*$")
LINK_OR_URL_RE = re.compile(r"(https?://|\]\([^)]+\)|^\[[^\]]+\]:)")


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Markdown file and return `(line, rule, message)` tuples."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read()

    if do_fix:
        lines_fixed = [line.rstrip(" \t") for line in raw.splitlines()]
        cleaned = re.sub(r"\n{3,}", "\n\n", "\n".join(lines_fixed))
        if lines_fixed:
            cleaned += "\n"
        if cleaned != raw:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(cleaned)
            raw = cleaned

    issues: list[tuple[int, str, str]] = []
    lines = raw.splitlines()
    in_fence = False
    fence_char = ""
    blank_streak = 0

    start_idx = 1
    if lines and lines[0].strip() == "---":
        for fm_idx in range(1, len(lines)):
            if lines[fm_idx].strip() == "---":
                start_idx = fm_idx + 2
                break

    for idx in range(start_idx, len(lines) + 1):
        line = lines[idx - 1]
        fence_match = FENCE_RE.match(line)
        if fence_match:
            marker = fence_match.group(2)
            info = fence_match.group(3).strip()
            if not in_fence:
                in_fence = True
                fence_char = marker[0]
                if not info:
                    msg = (
                        "Declare a language on fenced code blocks "
                        "(e.g. ```bash or ```text)."
                    )
                    issues.append((idx, "md-fenced-lang", msg))
            elif marker[0] == fence_char:
                in_fence = False
                fence_char = ""
            blank_streak = 0
            continue

        if in_fence:
            continue

        if line.endswith((" ", "\t")):
            msg = (
                "Avoid trailing whitespace "
                "(use explicit `\\` if a hard break is needed)."
            )
            issues.append((idx, "md-trailing-spaces", msg))

        if not line.strip():
            blank_streak += 1
            if blank_streak >= 2:
                issues.append(
                    (
                        idx,
                        "md-multiple-blanks",
                        "Avoid multiple consecutive blank lines.",
                    )
                )
            continue
        blank_streak = 0

        if (
            idx > start_idx
            and SETEXT_RE.match(line)
            and lines[idx - 2].strip()
            and not lines[idx - 2].lstrip().startswith(("|", "-"))
        ):
            msg = (
                "Use ATX-style `# Heading` syntax instead of setext "
                "underline headings."
            )
            issues.append((idx, "md-atx-headings", msg))

        stripped = line.lstrip()
        is_exempt = (
            stripped.startswith(("#", "|"))
            or LINK_OR_URL_RE.search(line) is not None
        )
        if len(line) > 80 and not is_exempt:
            msg = f"Line exceeds 80 characters ({len(line)} > 80)."
            issues.append((idx, "md-line-length", msg))

    return issues


def main() -> int:
    """Run deterministic Google Markdown Style checks on CLI file paths."""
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
