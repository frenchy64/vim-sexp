#!/usr/bin/env bash
# Meta regression test for the raise test runner: verify that tests/raise_runner.sh
# actually reports failures.
# Feeds raise_runner.sh a cases file containing one deliberately wrong expectation and
# asserts that the run exits nonzero and reports that case as FAIL.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Intentionally failing: the expected output is wrong on purpose.
cat > "$WORK/cases.txt" <<'CASES'
deliberate failure|(c)|c|\o|(intentionally-wrong)
CASES

out=$(RAISE_CASES_FILE="$WORK/cases.txt" "$ROOT/tests/raise_runner.sh" 2>&1)
status=$?

fail=0
if [ "$status" -eq 0 ]; then
  echo "FAIL  meta: raise_runner.sh exited 0 although a case must fail"; fail=1
fi
for kind in nvim vim; do
  if ! grep -q "^FAIL  \[$kind\] deliberate failure:" <<< "$out"; then
    echo "FAIL  meta: no FAIL line for [$kind] deliberate failure"; fail=1
  fi
done
if ! grep -q '^pass=0 fail=2$' <<< "$out"; then
  echo "FAIL  meta: summary was not 'pass=0 fail=2'"; fail=1
fi

if [ "$fail" -eq 0 ]; then
  echo "PASS  meta: raise_runner.sh reports an intentional failure (exit=$status)"
fi
exit "$fail"
