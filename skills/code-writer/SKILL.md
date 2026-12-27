---
name: code-writer
description: "Delegate boilerplate code generation to a secondary worker backend, grounded in Google's compacted Markdown style guides (google/styleguide gh-pages). Use for tests, config, docstrings, type stubs, or any generation where >80% is predictable from reference files."
---

Run the bundled `code-write` script (using `${PLUGIN_ROOT}` in Antigravity/Gemini, `${CLAUDE_PLUGIN_ROOT}` in Claude Code, or the plugin directory path):

```bash
# Generate and write directly to target file (auto-fetches, caches & compacts matching Google .md style guide)
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write --spec "<what to generate>" --reference <reference-file> --target <output-path>

# Output to stdout instead (omit --target)
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write --spec "<what to generate>" --reference <reference-file>

# Override language, supply a local guide, refresh cache, or skip the style guide
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write --lang python --spec "<what>" --reference ref.py --target out.py
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write --guide-file ./style.md --spec "<what>" --reference ref.py --target out.py
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-write --no-styleguide --spec "<what>" --reference ref.py --target out.py
```

By default, `code-write` infers the language from `--target` (falling back to `--reference`), loads the matching pre-compacted Google `.md` guide from the bundled `styleguides/` directory (zero internet calls at runtime), and sends it only to the worker backend — zero style guide tokens enter your context. If a rule conflicts with the reference file's established local conventions, the worker prefers local consistency. Run `scripts/update-styleguides` (or pass `--refresh`) only when you want to re-sync from upstream.

Each call is independent. To build on what was just generated, pass that file as the `--reference` for the next call.

Review the output and make surgical edits for the parts that need deeper reasoning.
