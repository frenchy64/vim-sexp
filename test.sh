#!/usr/bin/env bash
# Run every test under tests/: the keys suite and the meta test of the runner.
# Uses GNU parallel to run them at once when installed (output kept in order);
# otherwise runs them one after the other.
# Usage: ./test.sh [-v] [cases-dir]
#   -v         passed through to the keys suite (print passing cases)
#   cases-dir  directory of *.txt case files, or a single case file, to run
#              instead of tests/cases. A relative path is resolved from the
#              directory you run test.sh in.
#              Only the keys suite uses it; the meta test always runs its own cases.
set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/tests" && pwd)"
TESTS=(keys_runner.sh keys_runner_meta.sh)

VERBOSE_ARG=""
CASES_DIR=""
STAGE=""
for arg in "$@"; do
  case "$arg" in
    -v) VERBOSE_ARG="-v" ;;
    -*) echo "unknown option: $arg" >&2; echo "Usage: $0 [-v] [cases-dir]" >&2; exit 2 ;;
    *)
      if [ -n "$CASES_DIR" ]; then
        echo "only one cases-dir may be given" >&2; exit 2
      fi
      # Resolve now, while still in the caller's directory.
      if [ -f "$arg" ]; then
        # A single case file: stage it alone in a temp directory.
        if [ -z "$STAGE" ]; then
          STAGE="$(mktemp -d)"
          trap 'rm -rf "$STAGE"' EXIT
        fi
        cp "$arg" "$STAGE/" || exit 2
        CASES_DIR="$STAGE"
      elif ! CASES_DIR="$(cd "$arg" 2>/dev/null && pwd)"; then
        echo "cases-dir not found: $arg" >&2; exit 2
      fi
      ;;
  esac
done

run_one() {
  echo "== $1"
  if [ "$1" = keys_runner.sh ] && [ -n "$CASES_DIR" ]; then
    KEYS_CASES_DIR="$CASES_DIR" "$DIR/$1" $VERBOSE_ARG
  else
    "$DIR/$1" $VERBOSE_ARG
  fi
}

status=0
if command -v parallel >/dev/null 2>&1 && parallel --version 2>/dev/null | head -1 | grep -q GNU; then
  export DIR VERBOSE_ARG CASES_DIR
  export -f run_one
  parallel -j2 --keep-order run_one ::: "${TESTS[@]}" || status=1
else
  for t in "${TESTS[@]}"; do
    run_one "$t" || status=1
  done
fi

if [ "$status" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "SOME TESTS FAILED"; fi
exit "$status"
