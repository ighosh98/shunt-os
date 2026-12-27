#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0
FAIL=0

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

# Create small (10 lines) and large (400 lines) fixture files
seq 1 10 > "$tmpdir/small.txt"
seq 1 400 > "$tmpdir/large.txt"

assert_decision() {
  local name="$1" hook="$2" payload="$3" expected="$4"
  local actual
  actual=$(printf '%s' "$payload" | bash "$ROOT/hooks/$hook" | jq -r '.decision')
  if [ "$actual" = "$expected" ]; then
    echo "PASS: $name ($actual)"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name (expected=$expected, actual=$actual)"
    FAIL=$((FAIL + 1))
  fi
}

echo "--- AGY/Gemini hook payloads ---"
assert_decision "AGY read_file small" check-file-size \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"read_file\",\"args\":{\"Path\":\"$tmpdir/small.txt\"}}}" "allow"
assert_decision "AGY read_file large" check-file-size \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"read_file\",\"args\":{\"Path\":\"$tmpdir/large.txt\"}}}" "deny"
assert_decision "AGY read_file large with StartLine" check-file-size \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"read_file\",\"args\":{\"Path\":\"$tmpdir/large.txt\",\"StartLine\":1,\"EndLine\":50}}}" "allow"
assert_decision "AGY run_command cat large" check-bash-read \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"cat $tmpdir/large.txt\"}}}" "deny"
assert_decision "AGY run_command cat large piped" check-bash-read \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"cat $tmpdir/large.txt | grep 42\"}}}" "allow"
assert_decision "AGY run_command cat small" check-bash-read \
  "{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"cat $tmpdir/small.txt\"}}}" "allow"

echo "--- Claude Code hook payloads ---"
assert_decision "Claude Read small" check-file-size \
  "{\"tool_input\":{\"file_path\":\"$tmpdir/small.txt\"}}" "allow"
assert_decision "Claude Read large" check-file-size \
  "{\"tool_input\":{\"file_path\":\"$tmpdir/large.txt\"}}" "block"
assert_decision "Claude Read large with offset" check-file-size \
  "{\"tool_input\":{\"file_path\":\"$tmpdir/large.txt\",\"offset\":1,\"limit\":50}}" "allow"
assert_decision "Claude Bash cat large" check-bash-read \
  "{\"tool_input\":{\"command\":\"cat $tmpdir/large.txt\"}}" "block"
assert_decision "Claude Bash cat large redirect" check-bash-read \
  "{\"tool_input\":{\"command\":\"cat $tmpdir/large.txt > /dev/null\"}}" "allow"

echo "--- Delegation scripts (custom stub backend) ---"
out=$(SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD='echo "- stubbed-answer"' \
  bash "$ROOT/scripts/bulk-read" --question "What is in here?" --paths "$tmpdir/small.txt" 2>/dev/null)
if [ "$out" = "- stubbed-answer" ]; then
  echo "PASS: bulk-read custom backend"
  PASS=$((PASS + 1))
else
  echo "FAIL: bulk-read custom backend (got: $out)"
  FAIL=$((FAIL + 1))
fi

SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD='printf "\140\140\140ts\nexport const x = 1;\n\140\140\140\n"' \
  bash "$ROOT/scripts/code-write" --no-styleguide --spec "export x" --reference "$tmpdir/small.txt" --target "$tmpdir/out.ts" 2>/dev/null
if [ "$(cat "$tmpdir/out.ts")" = "export const x = 1;" ]; then
  echo "PASS: code-write strips fences and writes target"
  PASS=$((PASS + 1))
else
  echo "FAIL: code-write target output (got: $(cat "$tmpdir/out.ts"))"
  FAIL=$((FAIL + 1))
fi

echo "--- Codex backend (stub binary) ---"
mkdir -p "$tmpdir/bin"
cat <<'STUB' > "$tmpdir/bin/codex"
#!/bin/bash
printf '%s\n' "- codex-args:$*"
STUB
chmod +x "$tmpdir/bin/codex"

codex_out=$(PATH="$tmpdir/bin:$PATH" SHUNT_OS_BACKEND=codex \
  bash "$ROOT/scripts/bulk-read" --question "What is in here?" --paths "$tmpdir/small.txt" 2>/dev/null)
if [ "$codex_out" = "- codex-args:exec -" ]; then
  echo "PASS: bulk-read codex backend"
  PASS=$((PASS + 1))
else
  echo "FAIL: bulk-read codex backend (got: $codex_out)"
  FAIL=$((FAIL + 1))
fi

codex_model_out=$(PATH="$tmpdir/bin:$PATH" SHUNT_OS_BACKEND=codex SHUNT_OS_CODEX_MODEL="o4-mini" \
  bash "$ROOT/scripts/bulk-read" --question "What is in here?" --paths "$tmpdir/small.txt" 2>/dev/null)
if [ "$codex_model_out" = "- codex-args:exec -m o4-mini -" ]; then
  echo "PASS: bulk-read codex backend with SHUNT_OS_CODEX_MODEL"
  PASS=$((PASS + 1))
else
  echo "FAIL: bulk-read codex backend with model (got: $codex_model_out)"
  FAIL=$((FAIL + 1))
fi

echo "--- Code review & styleguide compaction ---"
cat <<'GUIDE' > "$tmpdir/sample-guide.md"
<!-- comment -->
<style>
body { color: red; }
</style>

# Sample Style Guide

* TOC
{:toc}

<div class="numbered"></div>
<a id="s1"></a>

## 1 Background

Verbose background prose that wastes tokens.

### 2.1 Exceptions

#### 2.1.1 Definition

An exception is an event.

#### 2.1.2 Pros

Helpful.

#### 2.1.3 Cons

Can be misused.

#### 2.1.4 Decision

Raise `ValueError` for precondition violations.
GUIDE

compacted=$(python3 "$ROOT/scripts/styleguide-compact" "$tmpdir/sample-guide.md")
if printf '%s' "$compacted" | grep -q "Raise \`ValueError\`" \
  && ! printf '%s' "$compacted" | grep -q "Verbose background prose" \
  && ! printf '%s' "$compacted" | grep -q "An exception is an event" \
  && ! printf '%s' "$compacted" | grep -q "color: red" \
  && ! printf '%s' "$compacted" | grep -q "numbered"; then
  echo "PASS: styleguide-compact strips noise and non-normative sections"
  PASS=$((PASS + 1))
else
  echo "FAIL: styleguide-compact output unexpected: $compacted"
  FAIL=$((FAIL + 1))
fi

list_out=$(bash "$ROOT/scripts/code-review" --list-langs)
if printf '%s' "$list_out" | grep -q "python.*pyguide.md" && printf '%s' "$list_out" | grep -q "rust.*rustguide.md"; then
  echo "PASS: code-review --list-langs lists Google Markdown guides"
  PASS=$((PASS + 1))
else
  echo "FAIL: code-review --list-langs unexpected: $list_out"
  FAIL=$((FAIL + 1))
fi

printf 'def foo():\n    raise Exception("bad")\n' > "$tmpdir/bad.py"
review_out=$(SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD='in=$(cat); printf "%s" "$in" | grep -q "Raise \`ValueError\`" && printf "%s" "$in" | grep -q "   2:     raise Exception" && echo "- bad.py:2 — [Exceptions] avoid bare Exception"' \
  bash "$ROOT/scripts/code-review" --guide-file "$tmpdir/sample-guide.md" --paths "$tmpdir/bad.py" 2>/dev/null)
if [ "$review_out" = "- bad.py:2 — [Exceptions] avoid bare Exception" ]; then
  echo "PASS: code-review passes compacted guide and numbered file to worker"
  PASS=$((PASS + 1))
else
  echo "FAIL: code-review output unexpected (got: $review_out)"
  FAIL=$((FAIL + 1))
fi

write_guide_out=$(SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD='in=$(cat); printf "%s" "$in" | grep -q "Raise \`ValueError\`" && ! printf "%s" "$in" | grep -q "Verbose background prose" && echo "def ok(): pass"' \
  bash "$ROOT/scripts/code-write" --guide-file "$tmpdir/sample-guide.md" --spec "write ok()" --reference "$tmpdir/small.txt" 2>/dev/null)
if [ "$write_guide_out" = "def ok(): pass" ]; then
  echo "PASS: code-write injects compacted styleguide into worker prompt"
  PASS=$((PASS + 1))
else
  echo "FAIL: code-write styleguide output unexpected (got: $write_guide_out)"
  FAIL=$((FAIL + 1))
fi

echo "--- Summary: $PASS passed, $FAIL failed ---"
[ "$FAIL" -eq 0 ]
