#!/usr/bin/env python3
"""Zero-dependency deterministic Google Python Style Guide AST checker.

Enforces high-signal rules from pyguide.md using Python's built-in `ast`:
- Syntax validity
- Line length <= 80 chars (excluding URLs, imports, and lint pragmas)
- Tab indentation ban (4 spaces required)
- Wildcard imports (`from x import *`) and multi-imports (`import a, b`) ban
- Mutable default arguments (`def f(x=[])`, `{}`, `set()`) ban
- Bare `except:` without re-raise and generic `raise Exception(...)` ban
- Naming conventions: `CapWords` classes, `lower_with_under` functions
"""

from __future__ import annotations

import argparse
import ast
import re

CAP_WORDS_RE = re.compile(r"^_?[A-Z][a-zA-Z0-9]*$")
SNAKE_RE = re.compile(r"^_{0,2}[a-z][a-z0-9_]*_{0,2}$|^__[a-z0-9_]+__$")
LONG_LINE_EXEMPT_RE = re.compile(
    r"(https?://|pylint:\s*disable|type:\s*ignore|noqa|#\s*pragma:)"
)
MUTABLE_CALLS = {"list", "dict", "set"}


def fix_whitespace(text: str) -> str:
    """Strip trailing spaces/tabs from every line and ensure final newline."""
    lines = [line.rstrip(" \t") for line in text.splitlines()]
    return "\n".join(lines) + ("\n" if lines else "")


def has_reraise(handler: ast.ExceptHandler) -> bool:
    """Return True if an `except` handler contains a `raise` statement."""
    return any(isinstance(node, ast.Raise) for node in ast.walk(handler))


def _check_function(
    node: ast.FunctionDef | ast.AsyncFunctionDef,
    issues: list[tuple[int, str, str]],
) -> None:
    """Check function naming and default argument mutability."""
    if not SNAKE_RE.match(node.name) and not node.name.startswith("visit_"):
        issues.append(
            (
                node.lineno,
                "py-func-name",
                f"Function `{node.name}` should use lower_with_under (§3.16).",
            )
        )
    kw_defs = [d for d in node.args.kw_defaults if d is not None]
    for default in list(node.args.defaults) + kw_defs:
        is_literal_mut = isinstance(default, (ast.List, ast.Dict, ast.Set))
        is_call_mut = (
            isinstance(default, ast.Call)
            and isinstance(default.func, ast.Name)
            and default.func.id in MUTABLE_CALLS
        )
        if is_literal_mut or is_call_mut:
            msg = (
                f"Do not use mutable default arguments in `{node.name}` "
                "(§2.12)."
            )
            issues.append((node.lineno, "py-mutable-default", msg))
            break


def check_file(path: str, do_fix: bool) -> list[tuple[int, str, str]]:
    """Inspect a Python file and return `(line, rule, message)` tuples."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read()

    if do_fix:
        cleaned = fix_whitespace(raw)
        if cleaned != raw:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(cleaned)
            raw = cleaned

    issues: list[tuple[int, str, str]] = []
    for idx, line in enumerate(raw.splitlines(), start=1):
        if "\t" in line:
            issues.append(
                (
                    idx,
                    "py-tabs",
                    "Use 4 spaces for indentation, never tabs (§3.4).",
                )
            )
        if len(line) > 80 and not LONG_LINE_EXEMPT_RE.search(line):
            stripped = line.strip()
            if " " in stripped and not stripped.startswith(
                ("import ", "from ")
            ):
                msg = (
                    f"Line exceeds 80 characters ({len(line)} > 80) (§3.2)."
                )
                issues.append((idx, "py-line-length", msg))

    try:
        tree = ast.parse(raw, filename=path)
    except SyntaxError as exc:
        issues.append((exc.lineno or 1, "py-syntax", f"SyntaxError: {exc.msg}"))
        return issues

    for node in ast.walk(tree):
        if isinstance(node, ast.ImportFrom):
            if any(alias.name == "*" for alias in node.names):
                issues.append(
                    (
                        node.lineno,
                        "py-wildcard-import",
                        "Do not use wildcard `from ... import *` (§2.2).",
                    )
                )
        elif isinstance(node, ast.Import) and len(node.names) > 1:
            issues.append(
                (
                    node.lineno,
                    "py-multi-import",
                    "Put each `import` on its own line (§3.13).",
                )
            )
        elif isinstance(node, ast.ClassDef):
            if not CAP_WORDS_RE.match(node.name):
                msg = f"Class `{node.name}` should use CapWords (§3.16)."
                issues.append((node.lineno, "py-class-name", msg))
        elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            _check_function(node, issues)
        elif isinstance(node, ast.ExceptHandler):
            if node.type is None and not has_reraise(node):
                issues.append(
                    (
                        node.lineno,
                        "py-bare-except",
                        "Never use bare `except:` unless re-raising (§2.4).",
                    )
                )
        elif isinstance(node, ast.Raise) and node.exc is not None:
            target = (
                node.exc.func
                if isinstance(node.exc, ast.Call)
                else node.exc
            )
            if isinstance(target, ast.Name) and target.id in {
                "Exception",
                "BaseException",
            }:
                msg = (
                    f"Do not raise generic `{target.id}` directly; "
                    "use a specific exception subclass (§2.4)."
                )
                issues.append((node.lineno, "py-generic-raise", msg))

    issues.sort(key=lambda item: item[0])
    return issues


def main() -> int:
    """Run deterministic Google Python Style checks on CLI file paths."""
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
