#!/usr/bin/env bash
# Start an interactive nvim that loads THIS checkout of vim-sexp and nothing else from
# your config, for trying changes in isolation.
#
# Usage: test/nvim-dev.sh [--no-ts] [FILE]
#   FILE     file to open (default: a scratch buffer with Clojure samples; :w to keep it)
#   --no-ts  stop tree-sitter for Clojure buffers, to exercise the legacy (regex) path
#
# Your own init.lua, plugins and shada are ignored (-u with a temp init, -i NONE). Tree-sitter
# parsers are still found from the normal data directory, so the tree-sitter path works.
# Default mappings are on; <LocalLeader> is backslash, so raise list is \o, raise element \O.

set -eu
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NO_TS=0
if [ "${1:-}" = "--no-ts" ]; then NO_TS=1; shift; fi

if ! command -v nvim >/dev/null 2>&1; then echo "nvim not found" >&2; exit 2; fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

SAMPLE="$WORK/sample.clj"
if [ $# -ge 1 ]; then
  TARGET="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
else
  TARGET="$SAMPLE"
  cat > "$SAMPLE" <<'EOF'
; Keys (LocalLeader is backslash here):
;   \o  raise list    - replace the enclosing list with the list under the cursor
;   \O  raise element - replace the enclosing list with the element under the cursor
; Try them on the forms below. Move the cursor onto the inner form, then press the key.
(do #?(:clj (foo)))
(a #(%))
(a #?@(:clj (foo)))
(do (x (y)))
EOF
fi

cat > "$WORK/init.lua" <<EOF
vim.opt.rtp:prepend('$ROOT')
vim.g.sexp_filetypes = 'lisp,scheme,clojure,fennel'
vim.cmd('filetype plugin indent on')
vim.cmd('runtime plugin/sexp.vim')
if $NO_TS == 1 then
  vim.api.nvim_create_autocmd('FileType', {
    pattern = 'clojure',
    callback = function() pcall(vim.treesitter.stop) end,
  })
end
EOF

echo "vim-sexp: $ROOT"
echo "file: $TARGET  (tree-sitter: $([ $NO_TS = 1 ] && echo off || echo on))"
nvim -u "$WORK/init.lua" -i NONE "$TARGET"
