---
name: bulk-reader
description: "Delegate bulk file reading to a secondary worker backend. Use when you need to read files >350 lines, answer questions across 3+ files, or summarize large diffs."
---

# Bulk Reader

Run the bundled `bulk-read` script (using `${PLUGIN_ROOT}` in
Antigravity/Gemini, `${CLAUDE_PLUGIN_ROOT}` in Claude Code, or the plugin
directory path):

```bash
"${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-.}}"/scripts/bulk-read \
  --question "<question>" --paths <file1> [<file2> ...]
```

Each call is independent. To ask a follow-up, ask again with the same
`--paths` — the files go to the worker model, never into your context, so
re-sending them costs you nothing.

Verify specific line numbers or exact values with a targeted read
(`StartLine`/`EndLine` or `offset`/`limit`) before using them in edits.
