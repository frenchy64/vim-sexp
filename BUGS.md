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

## 4. Re-indent results differ between Vim and Neovim

- `==` and `=-` run Vim's `=` operator through the filetype's `indentexpr`
  (`autoload/sexp.vim`, `sexp#indent`, `normal! ...=`). Each editor ships its own
  clojure indent script, and the two disagree on these inputs:
  - `==` on `b` in `(a\n  b)`: Neovim gives `(a\n b)`; Vim leaves `(a\n  b)` unchanged.
  - `=-` on `(a\nb)`: Neovim gives `(a\n b)`; Vim leaves `b` at column 0.
  - `==` on line 3 of `(a\n(b\nc))`: Neovim gives `(a\n (b\n  c))`; Vim leaves `c` at column 0.
- Expected: the same output in both editors, which is the correct indent for the
  Lisp layout (the first argument aligned one column in from the opening bracket).
- Already-correct inputs are in the suite and pass in both editors. The misindented
  input is pinned per editor with `[nvim]` and `[vim]` cases, placed next to each other
  in `tests/cases/indent-multiline.txt`. Those cases record the current divergence, not
  the desired output.

## 5. Legacy Vim without `syntax on` misdetects strings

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

## 6. Insert-mode closing bracket is not inserted when unpaired

- Docs (INSERT MODE MAPPINGS): `)` inserts a closing bracket if the corresponding
  opening bracket is unpaired.
- Top-level atoms, with no enclosing list, insert nothing in either editor:
  - `a b` with `A)` gives `a b` (expected `a b)`).
  - `(a) b` with cursor on `b` and `a)` gives `(a) b` (expected `(a) b)`).
- Inside an unclosed list, the editors differ: `(a b` with `A)` gives `(a b)` in
  Vim but `(a b` in Neovim.
- Excluded from the suite. Cases where the bracket is paired, or inside a string,
  pass and are in `tests/cases/insert-brackets.txt`.

## 7. Top-level comment alignment (`\A`) depends on the cursor

- Docs (`sexp_align_comments_top`): `\A` aligns trailing comments in the current
  top-level list, without moving the cursor.
- The same three-line input gives different output depending on the cursor:
  - Input `(a ; x`, ` bbbbbb ;yy`, ` c ;zzz)`, cursor on `a`: only the first
    comment is padded (`(a    ; x`), the other two lines are unchanged.
  - Same input, cursor on `c`: the first line is unchanged and `c    ;zzz)` is padded.
- With cursor on `bb` in `(a ; x`, `  (bb ; y))`, only the inner `(bb ; y)`
  comment is padded, not the outer one.
- Both editors give the same output, so this is not a Vim/Neovim divergence.
- Not pinned in the suite: the expected output has not been derived from the docs
  yet, so no case is added.

## Coverage notes

Covered now:
- Top-level `[[`/`]]` motions (multi-line files, since they need column-1 brackets).
  On a single line with no column-1 bracket they do nothing.
- `_smart` put and replace (`<Plug>(sexp_put_*)`, `<Plug>(sexp_replace*)`).
- Insert-mode opening round bracket (`i(`).
- Comment alignment (`\a`), multi-line raise, splice and clone.
- Indent, for already-correct inputs only (see bug 4).
- Contextual `p`, `P`, `gp`, `gP` with list registers (`tests/cases/put-list.txt`).
  Atom registers fall back to Vim's builtins by design.
- `<LocalLeader><p` and `<LocalLeader>>p` (put at list head and tail).
- Insert-mode opening brackets in strings, quotes, and `<BS>` on adjacent pairs
  (`tests/cases/insert-brackets.txt`).

Still not covered:
- Cost weights and other alignment options (`g:sexp_aligncom_*`). These need a
  case style that sets variables per case, which the runner does not have yet.
- `\A`: blocked by bug 7.
- Insert-mode closing brackets outside strings: blocked by bug 6.
