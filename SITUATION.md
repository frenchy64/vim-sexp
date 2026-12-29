# Clojure reader conditionals and `#()` break sexp raise (promote)

## Setup

- Editor: neovim. Config in `~/Projects/vimrc/nvim/init.lua`.
- Plugins: `tpope/vim-sexp-mappings-for-regular-people` (lines ~225-238) on top of
  `guns/vim-sexp`, pinned to `62086c04` (line ~240). This clone is at `b2ff453` (master HEAD),
  so the pinned commit is older. Check whether the bug exists at the pinned commit too.
- `<space>o` is the promote key. It is `sexp_raise_list` (`<LocalLeader>o`, see
  `autoload/sexp/data.vim:65`). `<space>O` is `sexp_raise_element`.
- `g:sexp_filetypes = 'lisp,scheme,clojure,fennel'`.

## Bug 1: reader conditional

    (do #?(:clj |(foo)))

Cursor on `(foo)`, press `<space>o`. Result: `(foo)` moves up to the level of `do`, so
`#?(...)` is dropped from around it. Expected: `(foo)` replaces the `#?(...)` form, or at least
stays inside the reader conditional.

## Bug 2: anonymous function

    #(|%|)

Press `<space>o` on `%`. Result: `#%`. Expected: `%` replaces the whole `#(...)` form.

## Working hypothesis

A search of `vim-sexp` for `#?`, `#(` and `'#'` finds nothing in `autoload/`, `plugin/` or
`ftplugin/clojure.vim`. The parser does not know the `#` reader prefixes. It treats `#?(` and
`#(` as a plain list with a stray `#` next to it, so raise removes the wrapper list and leaves
`#` behind. This is not confirmed by reading the raise code yet.

## Plan

1. Read `sexp#raise` (`autoload/sexp.vim:7278-7340`) and the element/list-boundary helpers to see
   where the `#` prefix is lost.
2. Reproduce both cases in a scratch buffer with `nvim --clean` and this clone on `runtimepath`.
3. Make the parser treat `#`, `#?`, `#?@` and `#(` as part of the list that follows, for
   Clojure filetypes only.
4. Add a test if the repo has a test harness for raise.

Branch: `fix-clojure-reader-conditionals`, based on `master` at `b2ff453`.
