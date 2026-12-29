#!/usr/bin/env bash
# Run every tests/test_*.sh and tests/test_*.py in parallel and print a summary.
#
#   tests/run.sh [name-filter]
#
# Compatible with macOS bash 3.2.
set -uo pipefail
TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

names="" pids=""
for t in "$TESTS_DIR"/test_*"${1:-}"*; do
  [ -f "$t" ] || continue
  name="$(basename "$t")"
  case "$name" in
    *.sh) "${BASH:-bash}" "$t" >"$OUT/$name" 2>&1 & ;;
    *.py) python3 "$t" >"$OUT/$name" 2>&1 & ;;
    *) continue ;;
  esac
  names="$names $name"
  pids="$pids $!"
done
[ -n "$names" ] || { echo "no tests matched" >&2; exit 2; }

failed=0
set -- $pids
for name in $names; do
  if wait "$1"; then echo "PASS $name"; else echo "FAIL $name"; failed=1; fi
  sed 's/^/  /' "$OUT/$name"
  shift
done
[ "$failed" = 0 ] && echo "ALL TESTS PASSED" || echo "TESTS FAILED"
exit "$failed"
