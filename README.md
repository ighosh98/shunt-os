# shunt-os

shunt-os is an ecosystem-agnostic fork of `shunt` that works across the three
major model ecosystems: **Codex**, **Claude Code** and **Antigravity (AGY)**,
from a single plugin directory.

## Motivation

Agentic coding and token usage have become particularly expensive. The goal is
to provide pre-processing and verification tooling that reduces dependency on
proprietary ecosystems and backends like AiKA.

From a code-writing standpoint, this repo enforces interpretable code for human
reviewers through file-size gates and deterministic + semantic code quality
checks.

## How it works

It uses four layers to keep large file reads and boilerplate generation out of
your primary agent's context while enforcing code quality checks
deterministically:

1. **Universal `PreToolUse` & `PostToolUse` Hooks** — auto-detect the ecosystem,
   block full-file reads over `SHUNT_OS_MIN_LINES` (default: `350`), and run
   zero-token deterministic code quality checks + auto-formatting on every
   direct file write or edit.
2. **Deterministic Per-Language Tooling (`tooling/<lang>/`)** — zero-token
   AST/structural checks that run out of the box alongside official
   formatters and linters (`pylintrc`, `gts` Prettier/Biome, `clang-format`,
   `ruff`, `shfmt`, `gofmt`, `rustfmt`, `google-java-format`, `verible`,
   `xmllint`) when installed.
3. **Pluggable Delegation Scripts** — `scripts/bulk-read`, `scripts/code-write`,
   and `scripts/code-review` route LLM work through a configurable backend
   (`auto`, `gemini`, `claude`, `codex`, `agy` or `custom`).
4. **Rules & Skills** — `rules/AGENTS.md` sets the code quality & file-size bar
   across sessions, while `skills/bulk-reader`, `skills/code-writer`, and
   `skills/code-review` instruct the agent how to invoke the scripts.

## Structure

```text
shunt-os/
├── plugin.json               # AGY native plugin manifest
├── hooks.json                # AGY PreToolUse + PostToolUse hooks (root)
├── gemini-extension.json     # Gemini CLI extension manifest
├── .claude-plugin/
│   └── plugin.json           # Claude Code plugin manifest
├── .codex-plugin/
│   └── plugin.json           # Codex plugin manifest
├── .antigravity-plugin/
│   └── plugin.json           # Antigravity (AGY) plugin manifest
├── rules/
│   └── AGENTS.md             # Always-on code quality & interpretability bar
├── hooks/
│   ├── hooks.json            # Claude Code PreToolUse + PostToolUse hooks
│   ├── check-file-size       # Universal file-read size gate
│   ├── check-bash-read       # Universal shell-read gate
│   └── post-write-style      # Universal PostToolUse deterministic style gate
├── scripts/
│   ├── lib/
│   │   ├── delegate.sh       # Pluggable backend dispatcher
│   │   └── styleguide.sh     # Style guide resolution
│   ├── bulk-read             # Delegates file reading
│   ├── code-write            # Delegates generation + deterministic repair loop
│   ├── code-review           # Two-stage deterministic + worker style review
│   ├── style-check           # Zero-token deterministic checker/formatter
│   ├── styleguide-compact    # Strips HTML/Jekyll noise & Pros/Cons sections
│   ├── update-styleguides    # Syncs bundled style guides
│   └── install-agy-global    # Installs shunt-os globally across AGY sessions
├── tooling/                  # Per-language deterministic configs & checkers
├── styleguides/              # Bundled compacted .md style guides (19 langs)
├── skills/
│   ├── bulk-reader/SKILL.md
│   ├── code-writer/SKILL.md
│   └── code-review/SKILL.md
└── evals/
    └── run.sh                # Verification suite + self-lint check
```

## Backends

Configure via environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `SHUNT_OS_MIN_LINES` | `350` | Line threshold above which full-file reads are blocked |
| `SHUNT_OS_BACKEND` | `auto` | `auto`, `gemini`, `claude`, `codex`, or `custom` |
| `SHUNT_OS_CUSTOM_CMD` | — | Shell command for `custom` backend (prompt on stdin) |
| `SHUNT_OS_GEMINI_MODEL` | CLI default | Model override for `gemini` backend |
| `SHUNT_OS_CLAUDE_MODEL` | CLI default | Model override for `claude` backend |
| `SHUNT_OS_CODEX_MODEL` | CLI default | Model override for `codex` backend |
| `SHUNT_OS_STYLEGUIDE_DIR` | `./styleguides` | Directory containing `.md` style guides |
| `SHUNT_OS_WRITE_RETRIES` | `1` | Worker repair retries in `code-write` on deterministic errors |
| `SHUNT_OS_POST_WRITE_LINT` | `1` | Set to `0` to disable `PostToolUse` checks on direct edits |

When `SHUNT_OS_BACKEND=auto`, it checks in order: `SHUNT_OS_CUSTOM_CMD`,
`gemini`, `claude`, `codex`.

## Usage

```bash
# Bulk read files
./scripts/bulk-read --question "What does this service do?" \
  --paths src/a.ts src/b.ts

# Generate boilerplate + run deterministic style-check --fix & repair loop
./scripts/code-write --spec "Write tests for UserService" \
  --reference tests/order.test.ts --target tests/user.test.ts

# Two-stage review (Stage 1: deterministic, Stage 2: worker + bundled .md guide)
./scripts/code-review --paths src/service.py

# Zero-token deterministic check / auto-format only (no LLM call)
./scripts/code-review --deterministic-only --paths src/service.py
./scripts/style-check --fix --paths src/service.py
./scripts/style-check --doctor
```

## Verification

```bash
bash evals/run.sh
```
