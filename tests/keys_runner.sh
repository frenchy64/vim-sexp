#!/usr/bin/env bash
# Integration tests: sexp key sequences (raise, splice, ...) must produce the exact expected text.
# Each case file in the cases directory runs in neovim and/or legacy Vim against this checkout.
# Each editor is started once; it runs its cases in sequence from a generated script.
#
# Usage: tests/keys_runner.sh [-v]
#   -v  also print passing cases
#
# Case file header (first non-blank, non-comment lines, before any case):
#   # style: single-line | multiline     (required)
# Files in the multiline style must be named *-multiline.txt, and only those.
#
# Editors are chosen per case. A case runs in every editor unless its name is prefixed with
# [nvim] or [vim], which scopes it to that editor. Put the nvim and vim variants of a case
# next to each other to show where the editors differ.
#
# single-line style, one case per line:
#   [scope] name | input line | cursor search pattern | normal keys | expected output
#
# multiline style, one block per case. Input and expected output are verbatim lines
# up to the next directive; blank lines inside them are kept:
#   @case [scope] <name>
#   @search <cursor search pattern>
#   @keys <normal keys>
#   @input
#   <input lines>
#   @expect
#   <expected lines>
#
# Blank lines and lines starting with # are ignored outside blocks.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CASES_DIR="${KEYS_CASES_DIR:-$ROOT/tests/cases}"
VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1
ALL_EDITORS="nvim vim"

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

# vim_dq <keys> -> double-quoted vimscript string literal. Backslashes are literal
# (so \o stays \o), and <Name> key notation (e.g. <M-j>) becomes a special key.
vim_dq() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=$(printf '%s' "$s" | sed -E 's/<(M-[^>]+|[A-Za-z0-9-]+)>/\\<\1>/g')
  printf '"%s"' "$s"
}

# split_scope <name> -> sets SCOPE (nvim, vim or empty) and BARE (name without the prefix).
split_scope() {
  SCOPE=""; BARE=$1
  case "$1" in
    '[nvim] '*) SCOPE=nvim; BARE=${1#'[nvim] '} ;;
    '[vim] '*)  SCOPE=vim;  BARE=${1#'[vim] '} ;;
  esac
}

# parse_file <file> -> appends one entry per case to the parallel arrays.
# Exits 2 with a message on a malformed file.
parse_file() {
  local file=$1 style="" line lineno=0 base
  local in_case=0 cname="" cpat="" ckeys="" cinput="" cexpect="" section=""
  base=$(basename "$file")

  # flush_case: store the case being built, then reset the builder.
  flush_case() {
    [ "$in_case" = 1 ] || return 0
    add_case "$cname" "$(printf '%s' "$cinput")" "$cpat" "$ckeys" "$(printf '%s' "$cexpect")"
    in_case=0; cname=""; cpat=""; ckeys=""; cinput=""; cexpect=""; section=""
  }
  die() { echo "$file:$lineno: $*" >&2; exit 2; }

  # add_case <name> <input> <pattern> <keys> <expected>: applies the case scope.
  add_case() {
    local allowed="" e
    split_scope "$1"
    for e in $ALL_EDITORS; do
      if [ -z "$SCOPE" ] || [ "$SCOPE" = "$e" ]; then allowed+="$e "; fi
    done
    names+=("$BARE"); inputs+=("$2"); pats+=("$3"); keyseqs+=("$4"); expecteds+=("$5")
    allowedlist+=("${allowed% }")
  }

  # Read the header: it must come before any case.
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    case "$line" in
      '# style: '*)   style=${line#'# style: '} ;;
      ''|'#'*) continue ;;
      *) lineno=$((lineno - 1)); break ;;
    esac
  done < "$file"
  [ -n "$style" ] || die "missing '# style:' header before first case"
  case "$style" in
    single-line) [[ "$base" == *-multiline.txt ]] && die "style single-line in a *-multiline.txt file" ;;
    multiline)   [[ "$base" == *-multiline.txt ]] || die "style multiline requires a *-multiline.txt file name" ;;
    *) die "unknown style '$style' (want single-line or multiline)" ;;
  esac

  if [ "$style" = single-line ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      lineno=$((lineno + 1))
      case "$line" in ''|'#'*) continue ;; esac
      local name input pat keys expected
      IFS='|' read -r name input pat keys expected <<< "$line"
      add_case "$name" "$input" "$pat" "$keys" "$expected"
    done < <(tail -n +$((lineno + 1)) "$file")
    return 0
  fi

  # multiline: directives and verbatim blocks.
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    case "$line" in
      '@case '*)
        flush_case; in_case=1; cname=${line#'@case '}; section=case ;;
      '@search '*) [ "$in_case" = 1 ] || die "@search outside a case"; cpat=${line#'@search '}; section=search ;;
      '@keys '*)   [ "$in_case" = 1 ] || die "@keys outside a case"; ckeys=${line#'@keys '}; section=keys ;;
      '@input')    [ "$in_case" = 1 ] || die "@input outside a case"; section=input ;;
      '@expect')   [ "$in_case" = 1 ] || die "@expect outside a case"; section=expect ;;
      *)
        case "$section" in
          input)  cinput+="$line"$'\n' ;;
          expect) cexpect+="$line"$'\n' ;;
          *)      [ -z "$line" ] || [[ "$line" == '#'* ]] || die "stray line outside a block: $line" ;;
        esac ;;
    esac
  done < <(tail -n +$((lineno + 1)) "$file")
  flush_case
}

# Parse every case file in the cases directory into parallel arrays.
names=(); inputs=(); pats=(); keyseqs=(); expecteds=(); allowedlist=()
for CASES_FILE in "$CASES_DIR"/*.txt; do
  parse_file "$CASES_FILE"
done
n_cases=${#names[@]}

# Which editors have at least one case to run.
run_editors=""
for kind in $ALL_EDITORS; do
  for ((i = 0; i < n_cases; i++)); do
    case " ${allowedlist[$i]} " in *" $kind "*) run_editors+="$kind "; break ;; esac
  done
done

# Write each case's input file up front.
for ((i = 0; i < n_cases; i++)); do
  printf '%s\n' "${inputs[$i]}" > "$WORK/case_$i.clj"
done

# build_script <editor> <script-path>
# Emits one block per case that runs in that editor: reload the input, set the filetype,
# run the search and keys, then write the buffer to the case's output file.
build_script() {
  local kind=$1 script=$2 i
  {
    for ((i = 0; i < n_cases; i++)); do
      case " ${allowedlist[$i]} " in *" $kind "*) ;; *) continue ;; esac
      local src="$WORK/case_$i.clj"
      local out="$WORK/${kind}_out_$i"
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

# Each editor runs once over its cases.
for kind in $run_editors; do
  command -v "$kind" >/dev/null 2>&1 || { echo "$kind not found" >&2; exit 2; }
  build_script "$kind" "$WORK/run_$kind.vim"
  if [ "$kind" = nvim ]; then
    nvim --headless -u "$WORK/init.vim" -S "$WORK/run_nvim.vim" >/dev/null 2>&1 </dev/null
  else
    vim -Nu "$WORK/init.vim" -es -S "$WORK/run_vim.vim" >/dev/null 2>&1 </dev/null
  fi
done

# Report: each case, then its result in every editor it runs in, so the nvim and vim
# results sit next to each other. Failing cases are always shown; passing cases with -v.
pass=0 fail=0
for ((i = 0; i < n_cases; i++)); do
  case_pass=1
  detail=""
  for kind in $ALL_EDITORS; do
    case " ${allowedlist[$i]} " in *" $kind "*) ;; *) continue ;; esac
    out="$WORK/${kind}_out_$i"
    if [ -f "$out" ]; then got=$(cat "$out"); else got="<no output>"; fi
    if [ "$got" = "${expecteds[$i]}" ]; then
      pass=$((pass + 1))
      detail+="      $kind: ok"$'\n'
    else
      fail=$((fail + 1)); case_pass=0
      detail+="      $kind: expected '${expecteds[$i]}', got '$got'"$'\n'
    fi
  done
  if [ $case_pass = 1 ]; then
    [ $VERBOSE = 1 ] && printf 'PASS  %s\n%s' "${names[$i]}" "$detail"
  else
    printf 'FAIL  %s\n%s' "${names[$i]}" "$detail"
  fi
done

echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
