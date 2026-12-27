#!/bin/bash
# Shared Google Markdown style guide resolution helpers.
# Source this file after lib/delegate.sh (uses shunt_os_tmpfile).

DEFAULT_GUIDE_URL="https://raw.githubusercontent.com/google/styleguide/gh-pages"
SHUNT_OS_STYLEGUIDE_BASE_URL="${SHUNT_OS_STYLEGUIDE_BASE_URL:-}"
if [[ -z "${SHUNT_OS_STYLEGUIDE_BASE_URL}" ]]; then
  SHUNT_OS_STYLEGUIDE_BASE_URL="${DEFAULT_GUIDE_URL}"
fi
SHUNT_OS_STYLEGUIDE_DIR="${SHUNT_OS_STYLEGUIDE_DIR:-}"

shunt_os_normalize_lang() {
  local raw
  raw=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  case "${raw}" in
    py | python) printf 'python' ;;
    cpp | cc | cxx | hpp | hh | hxx | c++ | c | h) printf 'cpp' ;;
    cs | csharp | c#) printf 'csharp' ;;
    java) printf 'java' ;;
    js | mjs | cjs | jsx | javascript) printf 'javascript' ;;
    ts | mts | cts | tsx | typescript) printf 'typescript' ;;
    go | golang) printf 'go' ;;
    rs | rust) printf 'rust' ;;
    sh | bash | zsh | shell) printf 'shell' ;;
    html | htm | css | scss) printf 'htmlcss' ;;
    json | jsonc) printf 'jsonc' ;;
    md | markdown) printf 'markdown' ;;
    m | mm | objc | objective-c) printf 'objc' ;;
    hs | haskell) printf 'haskell' ;;
    lisp | cl | common-lisp) printf 'lisp' ;;
    r) printf 'r' ;;
    v | sv | verilog) printf 'verilog' ;;
    vim | vimscript) printf 'vimscript' ;;
    xml | xsd | xsl) printf 'xml' ;;
    *) printf '' ;;
  esac
}

shunt_os_guide_path_for_lang() {
  case "$1" in
    python) printf 'pyguide.md' ;;
    cpp) printf 'cppguide.md' ;;
    csharp) printf 'csharpguide.md' ;;
    java) printf 'javaguide.md' ;;
    javascript) printf 'jsguide.md' ;;
    typescript) printf 'tsguide.md' ;;
    go) printf 'go/guide.md' ;;
    rust) printf 'rustguide.md' ;;
    shell) printf 'shellguide.md' ;;
    htmlcss) printf 'htmlcssguide.md' ;;
    jsonc) printf 'jsoncguide.md' ;;
    markdown) printf 'docguide/style.md' ;;
    objc) printf 'objcguide.md' ;;
    haskell) printf 'haskellguide.md' ;;
    lisp) printf 'lispguide.md' ;;
    r) printf 'Rguide.md' ;;
    verilog) printf 'verilogguide.md' ;;
    vimscript) printf 'vimscriptguide.md' ;;
    xml) printf 'xmlguide.md' ;;
    *) printf '' ;;
  esac
}

shunt_os_list_styleguide_langs() {
  cat <<'EOF'
python      pyguide.md
cpp         cppguide.md
csharp      csharpguide.md
java        javaguide.md
javascript  jsguide.md
typescript  tsguide.md
go          go/guide.md
rust        rustguide.md
shell       shellguide.md
htmlcss     htmlcssguide.md
jsonc       jsoncguide.md
markdown    docguide/style.md
objc        objcguide.md
haskell     haskellguide.md
lisp        lispguide.md
r           Rguide.md
verilog     verilogguide.md
vimscript   vimscriptguide.md
xml         xmlguide.md
EOF
}

# Resolves a bundled Google Markdown style guide from styleguides/ (offline
# at runtime unless --refresh is passed).
shunt_os_prepare_styleguide() {
  local script_dir="$1"
  local lang="$2"
  local guide_file="$3"
  local refresh="$4"
  local keep_prose="$5"
  local raw_guide="$6"
  local out_path_var="$7"
  local out_source_var="$8"
  local default_dir="${script_dir}/../styleguides"
  local styleguide_dir="${SHUNT_OS_STYLEGUIDE_DIR:-${default_dir}}"
  local rel_path=""
  local bundled_file=""
  local url=""
  local compact_file=""
  local compactor="${script_dir}/styleguide-compact"

  if [[ -n "${guide_file}" ]]; then
    if [[ ! -f "${guide_file}" || ! -r "${guide_file}" ]]; then
      echo "Error: guide file not found or unreadable: ${guide_file}" >&2
      return 1
    fi
    shunt_os_tmpfile compact_file || return 1
    if [[ "${raw_guide}" -eq 1 ]]; then
      cp "${guide_file}" "${compact_file}" || return 1
    elif [[ "${keep_prose}" -eq 1 ]]; then
      python3 "${compactor}" --stats --keep-prose "${guide_file}" \
        > "${compact_file}" || return 1
    else
      python3 "${compactor}" --stats "${guide_file}" \
        > "${compact_file}" || return 1
    fi
    printf -v "${out_path_var}" '%s' "${compact_file}"
    printf -v "${out_source_var}" '%s' "${guide_file}"
    return 0
  fi

  if [[ -z "${lang}" ]]; then
    echo "Error: no language resolved for style guide." >&2
    return 1
  fi
  rel_path=$(shunt_os_guide_path_for_lang "${lang}")
  if [[ -z "${rel_path}" ]]; then
    echo "Error: unsupported language '${lang}'." >&2
    return 1
  fi

  bundled_file="${styleguide_dir}/${rel_path}"
  if [[ "${refresh}" -eq 1 ]]; then
    mkdir -p "$(dirname "${bundled_file}")" || return 1
    url="${SHUNT_OS_STYLEGUIDE_BASE_URL}/${rel_path}"
    echo "[shunt-os: refreshing ${url} -> ${bundled_file}]" >&2
    if ! curl -fsSL "${url}" -o "${bundled_file}.tmp"; then
      rm -f "${bundled_file}.tmp"
      echo "Error: failed to fetch style guide from ${url}" >&2
      return 1
    fi
    if [[ "${raw_guide}" -eq 1 ]]; then
      mv "${bundled_file}.tmp" "${bundled_file}" || return 1
    elif [[ "${keep_prose}" -eq 1 ]]; then
      python3 "${compactor}" --stats --keep-prose "${bundled_file}.tmp" \
        > "${bundled_file}" || {
        rm -f "${bundled_file}.tmp"
        return 1
      }
      rm -f "${bundled_file}.tmp"
    else
      python3 "${compactor}" --stats "${bundled_file}.tmp" \
        > "${bundled_file}" || {
        rm -f "${bundled_file}.tmp"
        return 1
      }
      rm -f "${bundled_file}.tmp"
    fi
  elif [[ ! -s "${bundled_file}" ]]; then
    echo "Error: bundled style guide missing: ${bundled_file}" >&2
    return 1
  fi

  printf -v "${out_path_var}" '%s' "${bundled_file}"
  printf -v "${out_source_var}" '%s' "${bundled_file}"
}
