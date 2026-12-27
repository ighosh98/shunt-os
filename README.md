# shunt-os

shunt-os is an ecosystem-agnostic fork of `shunt` that works across the three major model ecosystems: **Codex**, **Claude Code** and **Antigravity (AGY)**, from a single plugin directory.

## Motivation
Agentic coding and token usage has become particularly expensive. The overall goal was to build the required pre-process tooling to reduce dependency on proprietary ecosystems and backends like AiKA.

From a code writing standpoint, this repo forces you to write more interpretable code for human reviewers by enforcing file sizes and code quality best practices. I would also like to develop more deterministic verification and code quality systems in the future.

## How it works
It uses three layers to keep large file reads and boilerplate generation out of your primary agent's context:

1. **Universal `PreToolUse` Hooks** — auto-detect the ecosystem and block full-file reads over `SHUNT_OS_MIN_LINES` (default: `350`).
2. **Pluggable Delegation Scripts** — `scripts/bulk-read`, `scripts/code-write`, and `scripts/code-review` route work through a configurable backend (`auto`, `gemini`, `claude`, `codex`, or `custom`).
3. **Skills** — `skills/bulk-reader`, `skills/code-writer`, and `skills/code-review` instruct the agent when and how to invoke the scripts and write good quality code..

## Structure

```text
shunt-os/
├── plugin.json               # AGY native plugin manifest
├── hooks.json                # AGY native PreToolUse hook registration (root)
├── gemini-extension.json     # Gemini CLI extension manifest
├── .claude-plugin/
│   └── plugin.json           # Claude Code plugin manifest
├── .codex-plugin/
│   └── plugin.json           # Codex plugin manifest
├── .antigravity-plugin/
│   └── plugin.json           # Antigravity (AGY) plugin manifest
├── hooks/
│   ├── hooks.json            # Claude Code PreToolUse hook registration
│   ├── check-file-size       # Universal file-read size gate
│   └── check-bash-read       # Universal shell-read (cat/head/tail/less/more) gate
├── scripts/
│   ├── lib/
│   │   ├── delegate.sh       # Pluggable backend dispatcher
│   │   └── styleguide.sh     # Bundled Google Markdown guide resolution
│   ├── bulk-read             # Delegates file reading
│   ├── code-write            # Delegates boilerplate generation (styleguide-grounded)
│   ├── code-review           # Delegates Google Markdown style guide reviews
│   ├── styleguide-compact    # Strips HTML/Jekyll noise & Definition/Pros/Cons sections
│   └── update-styleguides    # Re-syncs bundled guides from google/styleguide gh-pages
├── styleguides/              # Bundled, pre-compacted Google Markdown style guides (19 languages)
├── skills/
│   ├── bulk-reader/SKILL.md
│   ├── code-writer/SKILL.md
│   └── code-review/SKILL.md
└── evals/
    └── run.sh                # Verification suite for AGY + Claude hooks & scripts
```

## Backends

Configure via environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `SHUNT_OS_MIN_LINES` | `350` | Line threshold above which full-file reads are blocked |
| `SHUNT_OS_BACKEND` | `auto` | `auto`, `gemini`, `claude`, `codex`, or `custom` |
| `SHUNT_OS_CUSTOM_CMD` | — | Shell command for `custom` backend (receives prompt on stdin) |
| `SHUNT_OS_GEMINI_MODEL` | CLI default | Model override for `gemini` backend |
| `SHUNT_OS_CLAUDE_MODEL` | CLI default | Model override for `claude` backend |
| `SHUNT_OS_CODEX_MODEL` | CLI default | Model override for `codex` backend |
| `SHUNT_OS_STYLEGUIDE_DIR` | `./styleguides` | Directory containing bundled compacted Google `.md` guides |

When `SHUNT_OS_BACKEND=auto`, it checks in order: `SHUNT_OS_CUSTOM_CMD`, `gemini`, `claude`, `codex`.

## Usage

```bash
# Bulk read files
./scripts/bulk-read --question "What does this service do?" --paths src/a.ts src/b.ts

# Generate boilerplate matching a reference file + Google's compacted .md style guide
./scripts/code-write --spec "Write tests for UserService" --reference tests/order.test.ts --target tests/user.test.ts
# Opt out of style guide injection when you only want reference matching
./scripts/code-write --no-styleguide --spec "Write tests for UserService" --reference tests/order.test.ts --target tests/user.test.ts

# Review files against Google's official Markdown style guides (fetches, caches, compacts, offloads)
./scripts/code-review --paths src/service.py
./scripts/code-review --list-langs
```

## Verification

```bash
bash evals/run.sh
```
