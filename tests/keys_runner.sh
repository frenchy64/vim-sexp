#!/usr/bin/env bash
# Integration tests: sexp key sequences (raise, splice, ...) must produce the exact expected text.
# Each case in tests/cases/*.txt runs in neovim and in legacy Vim against this checkout.
# Each editor is started once; it runs every case in sequence from a generated script.
#
# Usage: tests/keys_runner.sh [-v]
#   -v  also print passing cases

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CASES_DIR="${KEYS_CASES_DIR:-$ROOT/tests/cases}"
VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1

if ! command -v nvim >/dev/null 2>&1; then echo "nvim not found" >&2; exit 2; fi
if ! command -v vim >/dev/null 2>&1; then echo "vim not found" >&2; exit 2; fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/init.vim" <<INIT
set nocompatible
filetype plugin indent on
syntax on
let g:sexp_filetypes = 'lisp,scheme,clojure,fennel'
set rtp^=$ROOT
runtime plugin/sexp.vim
INIT

# vim_quote <string> -> single-quoted vimscript string literal
vim_quote() {
  local s=$1
  s=${s//\'/\'\'}
  printf "'%s'" "$s"
}

# Parse every cases/*.txt file (one per operator) into parallel arrays.
names=(); inputs=(); pats=(); keyseqs=(); expecteds=()
for CASES_FILE in "$CASES_DIR"/*.txt; do
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  IFS='|' read -r name input pat keys expected <<< "$line"
  names+=("$name"); inputs+=("$input"); pats+=("$pat")
  keyseqs+=("$keys"); expecteds+=("$expected")
done < "$CASES_FILE"
done

n_cases=${#names[@]}

# Write each case's input file up front.
for ((i = 0; i < n_cases; i++)); do
  printf '%s\n' "${inputs[$i]}" > "$WORK/case_$i.clj"
done

# vim_dq <keys> -> double-quoted vimscript string literal. Backslashes are literal
# (so \o stays \o), and <Name> key notation (e.g. <M-j>) becomes a special key.
vim_dq() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=$(printf '%s' "$s" | sed -E 's/<(M-[^>]+|[A-Za-z0-9-]+)>/\\<\1>/g')
  printf '"%s"' "$s"
}

# build_script <script-path> <out-prefix>
# Emits one block per case: reload the input, set the filetype, run the search
# and keys, then write the buffer to the case's output file.
build_script() {
  local script=$1 prefix=$2 i
  {
    for ((i = 0; i < n_cases; i++)); do
      local src="$WORK/case_$i.clj"
      local out="$WORK/${prefix}_out_$i"
      echo "silent! %bwipeout!"
      echo "silent execute 'edit!' fnameescape($(vim_quote "$src"))"
      echo "silent! set ft=clojure"
      echo "try"
      echo "  call search($(vim_quote "${pats[$i]}"),'c')"
      echo "  execute 'normal ' . $(vim_dq "${keyseqs[$i]}")"
      echo "catch"
      echo "endtry"
      echo "silent execute 'write!' fnameescape($(vim_quote "$out"))"
    done
    echo "qall!"
  } > "$script"
}

build_script "$WORK/run_nvim.vim" nvim
build_script "$WORK/run_vim.vim" vim

# Each editor runs once over all cases.
nvim --headless -u "$WORK/init.vim" -S "$WORK/run_nvim.vim" >/dev/null 2>&1 </dev/null
vim -Nu "$WORK/init.vim" -es -S "$WORK/run_vim.vim" >/dev/null 2>&1 </dev/null

pass=0 fail=0
for kind in nvim vim; do
  for ((i = 0; i < n_cases; i++)); do
    out="$WORK/${kind}_out_$i"
    if [ -f "$out" ]; then
      got=$(cat "$out")
    else
      got="<no output>"
    fi
    label="[$kind] ${names[$i]}"
    if [ "$got" = "${expecteds[$i]}" ]; then
      pass=$((pass + 1)); [ $VERBOSE = 1 ] && echo "PASS  $label"
    else
      fail=$((fail + 1)); echo "FAIL  $label: expected '${expecteds[$i]}', got '$got'"
    fi
  done
done

echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
