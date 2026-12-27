#!/bin/bash
# Pluggable delegation backend for shunt-os.
#
# Select a backend via SHUNT_OS_BACKEND:
#   auto       (default) tries SHUNT_OS_CUSTOM_CMD, then gemini, claude, codex
#   gemini     pipes prompt to `gemini -p` (optionally with SHUNT_OS_GEMINI_MODEL)
#   claude     pipes prompt to `claude -p` (optionally with SHUNT_OS_CLAUDE_MODEL)
#   codex      pipes prompt to `codex exec -` (optionally with SHUNT_OS_CODEX_MODEL)
#   custom     pipes prompt to $SHUNT_OS_CUSTOM_CMD (evaluated via sh -c)

SHUNT_OS_BACKEND="${SHUNT_OS_BACKEND:-auto}"

SHUNT_OS_TMPFILES=()
shunt_os_tmpfile() {
  local f
  f=$(mktemp) || return 1
  SHUNT_OS_TMPFILES+=("$f")
  trap 'rm -f "${SHUNT_OS_TMPFILES[@]}"' EXIT
  printf -v "$1" '%s' "$f"
}

shunt_os_resolve_backend() {
  if [ "$SHUNT_OS_BACKEND" != "auto" ]; then
    printf '%s' "$SHUNT_OS_BACKEND"
    return 0
  fi
  if [ -n "${SHUNT_OS_CUSTOM_CMD:-}" ]; then
    printf 'custom'
  elif command -v gemini >/dev/null 2>&1; then
    printf 'gemini'
  elif command -v claude >/dev/null 2>&1; then
    printf 'claude'
  elif command -v codex >/dev/null 2>&1; then
    printf 'codex'
  else
    printf 'none'
  fi
}

shunt_os_preflight() {
  local backend
  backend=$(shunt_os_resolve_backend)
  case "$backend" in
    custom)
      if [ -z "${SHUNT_OS_CUSTOM_CMD:-}" ]; then
        echo "Error: SHUNT_OS_BACKEND=custom requires SHUNT_OS_CUSTOM_CMD to be set." >&2
        return 1
      fi
      ;;
    gemini)
      command -v gemini >/dev/null 2>&1 || { echo "Error: 'gemini' CLI not found on PATH." >&2; return 1; }
      ;;
    claude)
      command -v claude >/dev/null 2>&1 || { echo "Error: 'claude' CLI not found on PATH." >&2; return 1; }
      ;;
    codex)
      command -v codex >/dev/null 2>&1 || { echo "Error: 'codex' CLI not found on PATH." >&2; return 1; }
      ;;
    none)
      echo "Error: no worker backend found." >&2
      echo "Set SHUNT_OS_BACKEND to one of: gemini, claude, codex, custom (with SHUNT_OS_CUSTOM_CMD)." >&2
      return 1
      ;;
    *)
      echo "Error: unknown SHUNT_OS_BACKEND='$backend'." >&2
      return 1
      ;;
  esac
  return 0
}

shunt_os_system_prompt() {
  local mode_name="$1"
  case "$mode_name" in
    bulk-reader)
      cat <<'EOF'
You are a precise code analyst. Read the provided files and answer the question concisely.
Output structured bullets only. No greetings, no prose, no preambles, no summaries.
Lead every bullet with the exact name, type, or line number. Use nested bullets for details.
Skip anything the caller did not ask for.
EOF
      ;;
    code-writer)
      cat <<'EOF'
You generate code files based on a spec and reference files.
Match the existing patterns, conventions, naming, and style in the reference file.
When a <styleguide> block is provided, follow its rules; if a rule conflicts with the reference file's established local conventions, prefer local consistency.
Output only the code — no explanations, no markdown fences unless asked.
If the spec is ambiguous, make reasonable choices that match the patterns in the reference code.
EOF
      ;;
    code-reviewer)
      cat <<'EOF'
You are a strict, concise code reviewer enforcing the provided Google Markdown style guide.
Check ONLY the target files against the rules in the style guide. Ignore rules that do not apply.
Output structured bullets only — no greetings, no praise, no preamble, no summary.
Format each finding as:
- `<file>:<line>` — **[<section/rule>]** <issue> → <concrete fix>
If no violations are found, output: `- No Google style guide violations found.`
Prioritize substantive rule violations over nitpicks covered by auto-formatters.
EOF
      ;;
  esac
}

# Usage: shunt_os_invoke <mode_name> <message_file>
shunt_os_invoke() {
  local mode_name="$1" message_file="$2"
  local backend combined_file
  backend=$(shunt_os_resolve_backend)

  shunt_os_tmpfile combined_file || return 1
  {
    shunt_os_system_prompt "$mode_name"
    printf '\n---\n\n'
    cat "$message_file"
  } > "$combined_file"

  case "$backend" in
    custom)
      sh -c "$SHUNT_OS_CUSTOM_CMD" < "$combined_file"
      ;;
    gemini)
      if [ -n "${SHUNT_OS_GEMINI_MODEL:-}" ]; then
        gemini -m "$SHUNT_OS_GEMINI_MODEL" -p "Follow the instructions and answer the request on stdin." < "$combined_file"
      else
        gemini -p "Follow the instructions and answer the request on stdin." < "$combined_file"
      fi
      ;;
    claude)
      if [ -n "${SHUNT_OS_CLAUDE_MODEL:-}" ]; then
        claude --model "$SHUNT_OS_CLAUDE_MODEL" -p < "$combined_file"
      else
        claude -p < "$combined_file"
      fi
      ;;
    codex)
      if [ -n "${SHUNT_OS_CODEX_MODEL:-}" ]; then
        codex exec -m "$SHUNT_OS_CODEX_MODEL" - < "$combined_file"
      else
        codex exec - < "$combined_file"
      fi
      ;;
    *)
      echo "Error: unsupported backend '$backend'." >&2
      return 1
      ;;
  esac
}
