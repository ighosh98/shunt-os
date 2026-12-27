---
name: code-writer
description: "Delegate boilerplate code generation to a secondary worker backend, grounded in bundled Google Markdown style guides (styleguides/) and verified by a closed deterministic repair loop (tooling/<lang>/)."
---

# Code Writer

Run the bundled `code-write` script (using `${PLUGIN_ROOT}` in
Antigravity/Gemini, `${CLAUDE_PLUGIN_ROOT}` in Claude Code, or the plugin
directory path):

```bash
# Generate, write to --target, and run deterministic style-check --fix + repair
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --spec "<what to generate>" --reference <reference-file> \
  --target <output-path>

# Output to stdout instead (omit --target)
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --spec "<what to generate>" --reference <reference-file>

# Override language, supply a local guide, or skip styleguide / deterministic
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --lang python --spec "<what>" --reference ref.py --target out.py
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --guide-file ./style.md --spec "<what>" --reference ref.py --target out.py
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --no-styleguide --spec "<what>" --reference ref.py --target out.py
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write \
  --no-deterministic --spec "<what>" --reference ref.py --target out.py
```

How style enforcement works during generation:

1. **Prompt grounding (0 primary-context tokens)**: loads the matching
   pre-compacted Google `.md` guide from `styleguides/` (offline) and sends it
   to the worker backend alongside `--reference`. Local conventions in
   `--reference` win on conflict.
2. **Closed deterministic repair loop (`tooling/<lang>/`)**: runs
   `scripts/style-check --fix` on generated output (`--target` and stdout
   modes). If AST/structural violations remain, `code-write` feeds
   `<deterministic_violations>` back to the worker for automatic repair
   (`--retries <n>`, default `SHUNT_OS_WRITE_RETRIES=1`).
3. **Direct-edit guardrail (`PostToolUse` hook)**: follow-up surgical edits run
   through `hooks/post-write-style` (`style-check --fix`) automatically.

Each call is independent. To build on what was just generated, pass that file
as `--reference` for the next call.
