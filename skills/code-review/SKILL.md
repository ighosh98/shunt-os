---
name: code-review
description: "Review code against Google's official style guides using a two-stage pipeline: Stage 1 runs deterministic per-language AST/linter/formatter checks (tooling/<lang>/, zero tokens), and Stage 2 delegates semantic review against bundled Google Markdown style guides (styleguides/) to a worker backend."
---

# Code Review

Run the bundled `code-review` or `style-check` script (using `${PLUGIN_ROOT}`
in Antigravity/Gemini, `${CLAUDE_PLUGIN_ROOT}` in Claude Code, or the plugin
directory path):

```bash
# Full two-stage review: deterministic checks (0 tokens) + worker review
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review \
  --paths <file1> [<file2> ...]

# Pure deterministic check (0 LLM calls, 0 tokens)
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review \
  --deterministic-only --paths <file1> [<file2> ...]

# Run style-check directly with --fix auto-formatting
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/style-check \
  --fix --paths <file1> [<file2> ...]

# Inspect active deterministic engines & optional external linters per language
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/style-check --doctor

# List all 19 supported languages and their bundled Google Markdown guides
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --list-langs
```

Why this is both deterministic and token-efficient:

- **Stage 1 (`tooling/<lang>/`)** runs deterministic checks per file first at
  **zero token cost**: official Google configs (`pylintrc`, `gts`
  `.prettierrc.json`, `clang-format` Google style, `ruff.toml`, `shfmt`,
  `xmllint`, `verible`) when installed, plus built-in zero-dependency Python
  `ast`/structural checkers that always run out of the box.
- **Stage 2 (`styleguides/`)** uses pre-compacted canonical `.md` guides from
  `google/styleguide` (`gh-pages`, issue #970) bundled locally — zero internet
  calls at runtime — and passes `<deterministic_findings>` to the worker so it
  focuses on semantic/design rules without repeating linter output.

Prefer local repository conventions if a rule conflicts with existing code, and
mention the divergence.
