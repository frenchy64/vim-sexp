#!/usr/bin/env bash
# Integration tests: raising a list/element must replace the surrounding form exactly.
# Each case in test/raise_cases.txt runs headlessly in neovim and in legacy Vim (-Nu -es)
# against this checkout.
#
# Usage: test/raise.sh [-v]
#   -v  also print passing cases

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CASES_FILE="$ROOT/test/raise_cases.txt"
VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1

if ! command -v nvim >/dev/null 2>&1; then echo "nvim not found" >&2; exit 2; fi
if ! command -v vim >/dev/null 2>&1; then echo "vim not found" >&2; exit 2; fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/init.vim" <<INIT
set nocompatible
filetype plugin indent on
let g:sexp_filetypes = 'lisp,scheme,clojure,fennel'
set rtp^=$ROOT
runtime plugin/sexp.vim
INIT

# run_case <vim-kind: nvim|vim> <input> <pattern> <keys> -> prints result line
run_case() {
  local kind=$1 input=$2 pat=$3 keys=$4
  local f="$WORK/case.clj" out="$WORK/case.clj.out"
  printf '%s\n' "$input" > "$f"
  rm -f "$out"
  if [ "$kind" = nvim ]; then
    nvim --headless -u "$WORK/init.vim" \
      -c 'set ft=clojure' -c "call search('$pat','c')" -c "normal $keys" \
      -c "w! $out" -c 'qa!' "$f" >/dev/null 2>&1
  else
    vim -Nu "$WORK/init.vim" -es \
      -c 'set ft=clojure' -c "call search('$pat','c')" -c "normal $keys" \
      -c "w! $out" -c 'qa!' "$f" >/dev/null 2>&1
  fi
  if [ -f "$out" ]; then
    cat "$out"
  else
    echo "<no output>"
  fi
}

pass=0 fail=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  IFS='|' read -r name input pat keys expected <<< "$line"
  for kind in nvim vim; do
    got=$(run_case "$kind" "$input" "$pat" "$keys")
    label="[$kind] $name"
    if [ "$got" = "$expected" ]; then
      pass=$((pass + 1)); [ $VERBOSE = 1 ] && echo "PASS  $label"
    else
      fail=$((fail + 1)); echo "FAIL  $label: expected '$expected', got '$got'"
    fi
  done
done < "$CASES_FILE"

echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
