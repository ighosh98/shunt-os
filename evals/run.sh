#!/bin/bash
# Verification suite for shunt-os hooks, delegation scripts, deterministic
# per-language tooling, closed-loop repair, and self-dogfooding Google Style.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0
FAIL=0

tmpdir=$(mktemp -d)
trap 'rm -rf "${tmpdir}"' EXIT

seq 1 10 > "${tmpdir}/small.txt"
seq 1 400 > "${tmpdir}/large.txt"

record_pass() {
  echo "PASS: $1"
  PASS=$((PASS + 1))
}

record_fail() {
  echo "FAIL: $1"
  FAIL=$((FAIL + 1))
}

assert_decision() {
  local name="$1"
  local hook="$2"
  local payload="$3"
  local expected="$4"
  local actual
  actual=$(
    printf '%s' "${payload}" \
      | bash "${ROOT}/hooks/${hook}" \
      | jq -r '.decision'
  )
  if [[ "${actual}" == "${expected}" ]]; then
    record_pass "${name} (${actual})"
  else
    record_fail "${name} (expected=${expected}, actual=${actual})"
  fi
}

echo "--- AGY/Gemini hook payloads ---"
p_agy_small='{"hookEventName":"PreToolUse","toolCall":{"name":"read_file",'
p_agy_small+="\"args\":{\"Path\":\"${tmpdir}/small.txt\"}}}"
assert_decision "AGY read_file small" check-file-size "${p_agy_small}" "allow"

p_agy_large='{"hookEventName":"PreToolUse","toolCall":{"name":"read_file",'
p_agy_large+="\"args\":{\"Path\":\"${tmpdir}/large.txt\"}}}"
assert_decision "AGY read_file large" check-file-size "${p_agy_large}" "deny"

p_agy_range='{"hookEventName":"PreToolUse","toolCall":{"name":"read_file",'
p_agy_range+="\"args\":{\"Path\":\"${tmpdir}/large.txt\","
p_agy_range+='"StartLine":1,"EndLine":50}}}'
assert_decision "AGY read_file range" check-file-size "${p_agy_range}" "allow"

p_agy_cat='{"hookEventName":"PreToolUse","toolCall":{"name":"run_command",'
p_agy_cat+="\"args\":{\"CommandLine\":\"cat ${tmpdir}/large.txt\"}}}"
assert_decision "AGY cat large" check-bash-read "${p_agy_cat}" "deny"

p_agy_pipe='{"hookEventName":"PreToolUse","toolCall":{"name":"run_command",'
p_agy_pipe+="\"args\":{\"CommandLine\":\"cat ${tmpdir}/large.txt | grep 42\"}}}"
assert_decision "AGY cat piped" check-bash-read "${p_agy_pipe}" "allow"

p_agy_csmall='{"hookEventName":"PreToolUse","toolCall":{"name":"run_command",'
p_agy_csmall+="\"args\":{\"CommandLine\":\"cat ${tmpdir}/small.txt\"}}}"
assert_decision "AGY cat small" check-bash-read "${p_agy_csmall}" "allow"

echo "--- Claude Code hook payloads ---"
assert_decision "Claude Read small" check-file-size \
  "{\"tool_input\":{\"file_path\":\"${tmpdir}/small.txt\"}}" "allow"
assert_decision "Claude Read large" check-file-size \
  "{\"tool_input\":{\"file_path\":\"${tmpdir}/large.txt\"}}" "block"
assert_decision "Claude Read offset" check-file-size \
  "{\"tool_input\":{\"file_path\":\"${tmpdir}/large.txt\",\"offset\":1}}" \
  "allow"
assert_decision "Claude Bash cat large" check-bash-read \
  "{\"tool_input\":{\"command\":\"cat ${tmpdir}/large.txt\"}}" "block"
assert_decision "Claude Bash cat redirect" check-bash-read \
  "{\"tool_input\":{\"command\":\"cat ${tmpdir}/large.txt > /dev/null\"}}" \
  "allow"

echo "--- Delegation scripts (custom stub backend) ---"
out=$(
  SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD='echo "- stubbed-answer"' \
    bash "${ROOT}/scripts/bulk-read" \
    --question "What is in here?" --paths "${tmpdir}/small.txt" 2>/dev/null
)
if [[ "${out}" == "- stubbed-answer" ]]; then
  record_pass "bulk-read custom backend"
else
  record_fail "bulk-read custom backend (got: ${out})"
fi

fence_cmd='printf "\140\140\140ts\nexport const x = 1;\n\140\140\140\n"'
SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD="${fence_cmd}" \
  bash "${ROOT}/scripts/code-write" --no-styleguide \
  --spec "export x" --reference "${tmpdir}/small.txt" \
  --target "${tmpdir}/out.ts" 2>/dev/null
if [[ "$(cat "${tmpdir}/out.ts")" == "export const x = 1;" ]]; then
  record_pass "code-write strips fences and writes target"
else
  record_fail "code-write target output (got: $(cat "${tmpdir}/out.ts"))"
fi

echo "--- Codex backend (stub binary) ---"
mkdir -p "${tmpdir}/bin"
cat <<'STUB' > "${tmpdir}/bin/codex"
#!/bin/bash
printf '%s\n' "- codex-args:$*"
STUB
chmod +x "${tmpdir}/bin/codex"

codex_out=$(
  PATH="${tmpdir}/bin:${PATH}" SHUNT_OS_BACKEND=codex \
    bash "${ROOT}/scripts/bulk-read" \
    --question "What is in here?" --paths "${tmpdir}/small.txt" 2>/dev/null
)
if [[ "${codex_out}" == "- codex-args:exec -" ]]; then
  record_pass "bulk-read codex backend"
else
  record_fail "bulk-read codex backend (got: ${codex_out})"
fi

codex_model_out=$(
  PATH="${tmpdir}/bin:${PATH}" SHUNT_OS_BACKEND=codex \
    SHUNT_OS_CODEX_MODEL="o4-mini" \
    bash "${ROOT}/scripts/bulk-read" \
    --question "What is in here?" --paths "${tmpdir}/small.txt" 2>/dev/null
)
if [[ "${codex_model_out}" == "- codex-args:exec -m o4-mini -" ]]; then
  record_pass "bulk-read codex backend with SHUNT_OS_CODEX_MODEL"
else
  record_fail "bulk-read codex model (got: ${codex_model_out})"
fi

echo "--- Code review & styleguide compaction ---"
cat <<'GUIDE' > "${tmpdir}/sample-guide.md"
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

Raise ValueError for precondition violations.
GUIDE

compacted=$(
  python3 "${ROOT}/scripts/styleguide-compact" "${tmpdir}/sample-guide.md"
)
if printf '%s' "${compacted}" | grep -q "Raise ValueError" \
  && ! printf '%s' "${compacted}" | grep -q "Verbose background prose" \
  && ! printf '%s' "${compacted}" | grep -q "An exception is an event" \
  && ! printf '%s' "${compacted}" | grep -q "color: red" \
  && ! printf '%s' "${compacted}" | grep -q "numbered"; then
  record_pass "styleguide-compact strips noise and non-normative sections"
else
  record_fail "styleguide-compact output unexpected"
fi

list_out=$(bash "${ROOT}/scripts/code-review" --list-langs)
if printf '%s' "${list_out}" | grep -q "python.*pyguide.md" \
  && printf '%s' "${list_out}" | grep -q "rust.*rustguide.md"; then
  record_pass "code-review --list-langs lists Google Markdown guides"
else
  record_fail "code-review --list-langs unexpected"
fi

printf 'def foo():\n    raise Exception("bad")\n' > "${tmpdir}/bad.py"
rev_stub='in=$(cat); printf "%s" "$in" | grep -q "Raise ValueError" '
rev_stub+='&& printf "%s" "$in" | grep -q "<deterministic_findings>" '
rev_stub+='&& echo "- bad.py:1 — [Docstrings] missing docstring"'
review_out=$(
  SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD="${rev_stub}" \
    bash "${ROOT}/scripts/code-review" \
    --guide-file "${tmpdir}/sample-guide.md" \
    --paths "${tmpdir}/bad.py" 2>/dev/null
)
if printf '%s' "${review_out}" | grep -q "deterministic:py-generic-raise" \
  && printf '%s' "${review_out}" | grep -q "missing docstring"; then
  record_pass "code-review runs Stage 1 deterministic + Stage 2 worker in sync"
else
  record_fail "code-review output unexpected (got: ${review_out})"
fi

wr_stub='in=$(cat); printf "%s" "$in" | grep -q "Raise ValueError" '
wr_stub+='&& ! printf "%s" "$in" | grep -q "Verbose background" '
wr_stub+='&& echo "def ok(): pass"'
write_guide_out=$(
  SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD="${wr_stub}" \
    bash "${ROOT}/scripts/code-write" \
    --guide-file "${tmpdir}/sample-guide.md" \
    --spec "write ok()" --reference "${tmpdir}/small.txt" 2>/dev/null
)
if [[ "${write_guide_out}" == "def ok(): pass" ]]; then
  record_pass "code-write injects compacted styleguide into worker prompt"
else
  record_fail "code-write styleguide unexpected (got: ${write_guide_out})"
fi

echo "--- Deterministic per-language tooling (0 LLM tokens) ---"
cat <<'PYBAD' > "${tmpdir}/det_bad.py"
from os import *

class bad_class:
    def BadFunc(self, items=[]):
        try:
            raise Exception("boom")
        except:
            pass
PYBAD

py_det=$(
  bash "${ROOT}/scripts/code-review" --deterministic-only \
    --paths "${tmpdir}/det_bad.py" 2>/dev/null || true
)
if printf '%s' "${py_det}" | grep -q "py-wildcard-import" \
  && printf '%s' "${py_det}" | grep -q "py-class-name" \
  && printf '%s' "${py_det}" | grep -q "py-func-name" \
  && printf '%s' "${py_det}" | grep -q "py-mutable-default" \
  && printf '%s' "${py_det}" | grep -q "py-generic-raise" \
  && printf '%s' "${py_det}" | grep -q "py-bare-except"; then
  record_pass "deterministic Python AST checker catches 6 violations"
else
  record_fail "deterministic Python AST unexpected: ${py_det}"
fi

cat <<'TSBAD' > "${tmpdir}/det_bad.ts"
// @ts-ignore
var count = 1;
if (count == 2) {}
TSBAD

ts_det=$(bash "${ROOT}/scripts/style-check" --paths "${tmpdir}/det_bad.ts" \
  || true)
if printf '%s' "${ts_det}" | grep -q "ts-ignore" \
  && printf '%s' "${ts_det}" | grep -q "ts-no-var" \
  && printf '%s' "${ts_det}" | grep -q "ts-eqeqeq"; then
  record_pass "deterministic TS/JS checker catches @ts-ignore, var, and =="
else
  record_fail "deterministic TS/JS unexpected: ${ts_det}"
fi

cat <<'SHBAD' > "${tmpdir}/det_bad.sh"
#!/bin/bash
function bad_fn() {
  x=`pwd`
}
SHBAD

sh_det=$(bash "${ROOT}/scripts/style-check" --paths "${tmpdir}/det_bad.sh" \
  || true)
if printf '%s' "${sh_det}" | grep -q "sh-func-decl" \
  && printf '%s' "${sh_det}" | grep -q "sh-backticks"; then
  record_pass "deterministic Shell checker catches function kw and backticks"
else
  record_fail "deterministic Shell unexpected: ${sh_det}"
fi

printf '{"bad_key": 1}\n' > "${tmpdir}/det_bad.json"
json_det=$(bash "${ROOT}/scripts/style-check" \
  --paths "${tmpdir}/det_bad.json" || true)
if printf '%s' "${json_det}" | grep -q "json-property-name"; then
  record_pass "deterministic JSONC checker catches non-camelCase property"
else
  record_fail "deterministic JSONC unexpected: ${json_det}"
fi

doctor_out=$(bash "${ROOT}/scripts/style-check" --doctor)
if printf '%s' "${doctor_out}" | grep -q "tooling/python" \
  && printf '%s' "${doctor_out}" | grep -q "tooling/ts-js"; then
  record_pass "style-check --doctor reports per-language tooling status"
else
  record_fail "style-check --doctor output unexpected"
fi

echo "--- Closed-loop repair & PostToolUse hooks ---"
rep_cmd='in=$(cat); if printf "%s" "$in" | grep -q "<deterministic_violations>"'
rep_cmd+='; then echo "export const x = 1;"; else echo "var x = 1;"; fi'
SHUNT_OS_BACKEND=custom SHUNT_OS_CUSTOM_CMD="${rep_cmd}" \
  bash "${ROOT}/scripts/code-write" --no-styleguide --retries 1 \
  --spec "export x" --reference "${tmpdir}/small.txt" \
  --target "${tmpdir}/repaired.ts" 2>/dev/null
if [[ "$(cat "${tmpdir}/repaired.ts")" == "export const x = 1;" ]]; then
  record_pass "code-write repair loop auto-repairs deterministic violation"
else
  record_fail "code-write repair loop unexpected"
fi

printf 'var bad = 1;\n' > "${tmpdir}/hook_bad.ts"
printf 'export const good = 1;\n' > "${tmpdir}/hook_good.ts"

p_post_bad='{"hookEventName":"PostToolUse","toolCall":{"name":"write_file",'
p_post_bad+="\"args\":{\"Path\":\"${tmpdir}/hook_bad.ts\"}}}"
agy_post_bad=$(
  printf '%s' "${p_post_bad}" \
    | bash "${ROOT}/hooks/post-write-style" \
    | jq -r '.overwriteResult // empty'
)
claude_post_bad=$(
  printf '{"tool_input":{"file_path":"%s"}}' "${tmpdir}/hook_bad.ts" \
    | bash "${ROOT}/hooks/post-write-style" \
    | jq -r '.decision // empty'
)
p_post_good='{"hookEventName":"PostToolUse","toolCall":{"name":"write_file",'
p_post_good+="\"args\":{\"Path\":\"${tmpdir}/hook_good.ts\"}}}"
agy_post_good=$(
  printf '%s' "${p_post_good}" | bash "${ROOT}/hooks/post-write-style"
)

if printf '%s' "${agy_post_bad}" | grep -q "ts-no-var" \
  && [[ "${claude_post_bad}" == "block" ]] \
  && [[ "${agy_post_good}" == "{}" ]]; then
  record_pass "PostToolUse hook enforces checks on AGY & Claude writes/edits"
else
  record_fail "PostToolUse hook unexpected"
fi

echo "--- Self-dogfooding: Google Style check across shunt-os repo ---"
if bash "${ROOT}/scripts/style-check" --lang shell --paths \
  "${ROOT}/hooks/check-file-size" \
  "${ROOT}/hooks/check-bash-read" \
  "${ROOT}/hooks/post-write-style" \
  "${ROOT}/scripts/bulk-read" \
  "${ROOT}/scripts/code-write" \
  "${ROOT}/scripts/code-review" \
  "${ROOT}/scripts/style-check" \
  "${ROOT}/scripts/update-styleguides" \
  "${ROOT}/scripts/install-agy-global" \
  "${ROOT}/scripts/lib/delegate.sh" \
  "${ROOT}/scripts/lib/styleguide.sh" \
  "${ROOT}/evals/run.sh" \
  "${ROOT}"/tooling/*/run.sh \
  && bash "${ROOT}/scripts/style-check" --lang python --paths \
    "${ROOT}/scripts/styleguide-compact" \
    "${ROOT}"/tooling/*/*.py \
  && bash "${ROOT}/scripts/style-check" --lang jsonc --paths \
    "${ROOT}/plugin.json" \
    "${ROOT}/hooks.json" \
    "${ROOT}/gemini-extension.json" \
    "${ROOT}/hooks/hooks.json" \
    "${ROOT}/.claude-plugin/plugin.json" \
    "${ROOT}/.codex-plugin/plugin.json" \
    "${ROOT}/.antigravity-plugin/plugin.json" \
    "${ROOT}"/tooling/*/*.json \
    "${ROOT}"/tooling/*/.*.json \
  && bash "${ROOT}/scripts/style-check" --lang markdown --paths \
    "${ROOT}/README.md" \
    "${ROOT}/rules/AGENTS.md" \
    "${ROOT}"/skills/*/SKILL.md; then
  record_pass "all shunt-os Shell, Python, JSON, and Markdown pass Google Style"
else
  record_fail "shunt-os self-dogfooding style-check failed"
fi

echo "--- Summary: ${PASS} passed, ${FAIL} failed ---"
[[ "${FAIL}" -eq 0 ]]
