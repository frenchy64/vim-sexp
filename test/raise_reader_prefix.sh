#!/usr/bin/env bash
# Integration tests: raising a list/element out of a form that has a reader-macro prefix
# (#, #?, #?@) must replace the prefix too. Runs each case headlessly in neovim and in
# legacy Vim (-Nu -es) against this checkout.
#
# Usage: test/raise_reader_prefix.sh [-v]
#
# A case marked KNOWN_FAIL under nvim is a known bug in the tree-sitter list-range code
# (lua/sexp/ts.lua), not in the raise fix; it is reported as XFAIL and does not fail the
# run. If it starts passing it is reported as XPASS so the marker can be removed.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1

if ! command -v nvim >/dev/null 2>&1; then echo "nvim not found" >&2; exit 2; fi
if ! command -v vim >/dev/null 2>&1; then echo "vim not found" >&2; exit 2; fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/init.vim" <<EOF
set nocompatible
filetype plugin indent on
let g:sexp_filetypes = 'lisp,scheme,clojure,fennel'
set rtp^=$ROOT
runtime plugin/sexp.vim
EOF

# Each case: name | input line | cursor search pattern | normal keys | expected | flags
# flags: "nvim-known-fail" marks a known nvim (tree-sitter) failure.
CASES=(
  'reader-cond element|(do #?(:clj (foo)))|(foo|\O|(do (foo))'
  'reader-cond list|(do #?(:clj (foo)))|(foo|\o|(do (foo))'
  'splicing reader-cond list|(a #?@(:clj (foo)))|(foo|\o|(a (foo))'
  'cursor on ? of reader-cond element|(do #?(:clj (foo)))|?(|\O|#?(:clj (foo))|'
  'cursor on ( of reader-cond element|(do #?(:clj (foo)))|(:clj|\O|#?(:clj (foo))|'
  'cursor on f of reader-cond list|(do #?(:clj (foo)))|foo|\o|(do (foo))|'
  'cursor on f of reader-cond element|(do #?(:clj (foo)))|foo|\O|(do #?(:clj foo))|'
  'anon fn element|(a #(%))|%|\O|(a %)|'
  'cursor on # of reader-cond element|(do #?(:clj (foo)))|#?(|\O|#?(:clj (foo))'
  'cursor on # of anon fn element|(a #(%))|#(|\O|#(%)|'
  'plain nested list (regression)|(do (x (y)))|y|\o|(do (y))|'
  'plain list raise (regression)|(a b (c))|c|\o|(c)|'
)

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

pass=0 fail=0 xfail=0 xpass=0
for c in "${CASES[@]}"; do
  IFS='|' read -r name input pat keys expected flags <<< "$c"
  for kind in nvim vim; do
    got=$(run_case "$kind" "$input" "$pat" "$keys")
    label="[$kind] $name"
    if [ "$got" = "$expected" ]; then
      if [ "$kind" = nvim ] && [ "$flags" = nvim-known-fail ]; then
        xpass=$((xpass + 1)); echo "XPASS $label: remove the known-fail marker"
      else
        pass=$((pass + 1)); [ $VERBOSE = 1 ] && echo "PASS  $label"
      fi
    else
      if [ "$kind" = nvim ] && [ "$flags" = nvim-known-fail ]; then
        xfail=$((xfail + 1)); echo "XFAIL $label: expected '$expected', got '$got'"
      else
        fail=$((fail + 1)); echo "FAIL  $label: expected '$expected', got '$got'"
      fi
    fi
  done
done

echo "pass=$pass fail=$fail xfail=$xfail xpass=$xpass"
[ "$fail" -eq 0 ] && [ "$xpass" -eq 0 ]
