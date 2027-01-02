# Bugs found while filling out the keys test suite

Each case below was run in both Neovim and legacy Vim against this checkout
(`tests/keys_runner.sh`). Only cases that pass are in `tests/cases/`; the
behaviours below are excluded from the suite until they are fixed.

## 1. Round element wrap keys are swapped relative to the docs

- Docs (`doc/vim-sexp.txt`, WRAP COMMANDS): `<LocalLeader>W` is
  `sexp_round_head_wrap_element` and `<LocalLeader>w` is
  `sexp_round_tail_wrap_element`.
- Defaults (`autoload/sexp/data.vim`, lines 49-50): `sexp_round_head_wrap_element`
  is bound to `<LocalLeader>w` and `sexp_round_tail_wrap_element` to `<LocalLeader>W`.
- The list variants and the square/curly element variants match the docs, so only
  the round element pair is affected.
- Repro: input `(a b c)`, cursor on `b`.
  - `\W` then typing `x` gives `(a (bx) c)`: the cursor lands at the tail of the new list.
  - `\w` then typing ` x` gives `(a ( x b) c)`: the cursor lands at the head.
  - Expected from the docs: `\W` + `x` gives `(a (x b) c)` (head).

## 2. `[count]` on splice performs only one splice

- Docs (LIST MANIPULATION): `<LocalLeader>@` splices the current list into its
  parent scope `[count]` times.
- Count 1 works. Count 2 and 3 do not.
- Repro: `(a (b (c)) d)`, cursor on `c`, keys `2\@`.
  - Got: `(a b (c) d)`. Only the `(b ...)` level was removed.
  - Expected: `(a b c d)`.
- Repro: `(a (b c) d)`, cursor on `c`, keys `2\@`.
  - Got: `a (b c) d`. The outer list was removed and the current list was left alone.
  - Expected: `(a b c d)`.
- Repro: `(a (b (c (d e))) f)`, cursor on `e`, keys `3\@`.
  - Got: `(a b (c (d e)) f)`.
  - Expected: `(a b c d e f)`.

## 3. Insert at list head ignores a cursor on the list's opening bracket

- Docs (CURSOR INSERTION): `<LocalLeader>h` moves the cursor to the head of the
  current list (the list containing the cursor).
- The same cursor position works for `<LocalLeader>l`, and a cursor on `(` is
  treated as inside the list for raise and splice. Only `<LocalLeader>h` misses it.
- Repro: `(a b)`, cursor on `(`, keys `\hx`.
  - Got: `x(a b)`. The text is inserted before the list, in the parent scope.
  - Expected: `(x a b)`.
- Repro: `()`, cursor on `(`, keys `\hx`.
  - Got: `x()`.
  - Expected: `(x)`.

## 4. Legacy Vim without `syntax on` misdetects strings

- With `syntax on` both editors handle strings correctly. The test runner's
  init file did not enable syntax, so this was a harness gap, and the runner now
  enables it. Users who run Vim without syntax highlighting still see the bug.
- Repro (Vim, no syntax): input `(a "x y" b)`, cursor on `x`, keys `das`.
  - Got: `(a "x y" b)` (nothing deleted).
  - Expected: `(a  b)`.
- Repro (Vim, no syntax): input `(a ("x y") e)`, cursor on `x`, keys `\O`.
  - Got: `(a "x e)`.
  - Expected: `(a "x y" e)`.
- Neovim passes these cases without syntax highlighting.

## Not covered by the suite

- `<LocalLeader>p`/`P`/`gp`/`gP` (put and replace): unmapped by default, so Vim's
  builtins apply. The `sexp_put_*` and `sexp_replace*` commands are opt-in through
  `g:sexp_mappings`.
- Top-level motions `[[` and `]]`: they need brackets in column 1, which the
  one-line-per-case format cannot express.
- Indent (`==`, `=-`), comment alignment, and insert-mode mappings: the one-line
  format can't show a re-indent or a comment realignment.
