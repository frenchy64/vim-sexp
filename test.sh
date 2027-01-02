#!/usr/bin/env bash
# Run every test under tests/: the raise suite and the meta test of the runner.
# Uses GNU parallel to run them at once when installed (output kept in order);
# otherwise runs them one after the other.
# Usage: ./test.sh [-v]   (-v is passed through to the suites)
set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/tests" && pwd)"
TESTS=(raise_runner.sh raise_runner_meta.sh)

run_one() {
  echo "== $1"
  "$DIR/$1" $ARGS
}

ARGS="$*"
status=0
if command -v parallel >/dev/null 2>&1 && parallel --version 2>/dev/null | head -1 | grep -q GNU; then
  export DIR ARGS
  export -f run_one
  parallel -j2 --keep-order run_one ::: "${TESTS[@]}" || status=1
else
  for t in "${TESTS[@]}"; do
    run_one "$t" || status=1
  done
fi

if [ "$status" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "SOME TESTS FAILED"; fi
exit "$status"
