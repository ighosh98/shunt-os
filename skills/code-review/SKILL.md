---
name: code-review
description: "Review code against Google's official Markdown style guides (google/styleguide gh-pages) via a secondary worker backend. Only the matching language guide is fetched, compacted (HTML/Jekyll noise + non-normative Definition/Pros/Cons elided), and offloaded so zero style guide tokens enter the primary context."
---

Run the bundled `code-review` script (using `${PLUGIN_ROOT}` in Antigravity/Gemini, `${CLAUDE_PLUGIN_ROOT}` in Claude Code, or the plugin directory path):

```bash
# Auto-detect language from file extension, fetch & cache Google's .md guide, compact it, and review
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --paths <file1> [<file2> ...]

# Override language explicitly (run --list-langs to see all 19 supported Markdown guides)
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --lang python --paths src/a.py src/b.py

# Refresh cached guide from google/styleguide gh-pages
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --refresh --paths src/a.py

# Use a local/custom markdown guide offline
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --guide-file ./style.md --paths src/a.py

# List all supported languages and their upstream Google Markdown files
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/code-review --list-langs
```

Why this is token-efficient:
- Uses Google's canonical `.md` guides from `google/styleguide` (`gh-pages`, migrated in issue #970), pre-compacted and **bundled inside `styleguides/`** — zero internet calls at runtime. Run `scripts/update-styleguides` (or pass `--refresh`) only when you want to re-sync from upstream.
- Strips rendering noise (`<!-- ... -->`, `<style>`, `<a id>`, `<div class="numbered">`, TOC blocks) and elides non-normative `Definition` / `Pros` / `Cons` / `Background` sections via `scripts/styleguide-compact` (`--keep-prose` or `--raw-guide` to disable).
- Sends both the compacted guide and numbered target files to the configured worker backend — only concise `<file>:<line> — [rule] issue → fix` bullets return to your context.

Prefer local repository conventions if a rule conflicts with existing code, and mention the divergence.
