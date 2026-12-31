#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
"$SK/wt_up.sh" 9 demo --worktree-only >/dev/null
run() { out="$("$SK/wt_test.sh" 9 "$@" 2>&1)"; rc=$?; }

run; ok "nothing configured: fails" test "$rc" != 0
has "nothing configured: explained" "$out" "no checks are configured"
hasnt "nothing configured: no success message" "$out" "TESTS OK"
run --lint; ok "--lint without a command: fails" test "$rc" != 0
has "--lint without a command: names the setting" "$out" "FACTORY_LINT_CMD is not configured"

export FACTORY_LINT_CMD="echo linted"
run; eq "only lint configured: passes" "$rc" 0
has "only lint configured: runs it" "$out" "linted"
has "only lint configured: lists skipped checks" "$out" "Skipped: backend tests (FACTORY_BACKEND_TEST_CMD is not set), frontend tests"
has "only lint configured: counts checks" "$out" "TESTS OK (9): 1 check(s) passed"
run --lint --backend; ok "requested check is missing: fails" test "$rc" != 0
FACTORY_BACKEND_TEST_CMD=false run; ok "failing command: fails" test "$rc" != 0
FACTORY_BACKEND_TEST_CMD="false; true" run; ok "failure in the middle of a command: fails" test "$rc" != 0

export FACTORY_FRONTEND_TEST_CMD=false
for cmd in "exit 0" "set +e; true" "exec true"; do
  FACTORY_BACKEND_TEST_CMD="$cmd" run; ok "'$cmd' does not hide the next failing check" test "$rc" != 0
done
unset FACTORY_FRONTEND_TEST_CMD
FACTORY_BACKEND_TEST_CMD="exit 0" run; has "'exit 0' counts as a passed check" "$out" "2 check(s) passed"
for cmd in "   " "# pytest"; do
  FACTORY_BACKEND_TEST_CMD="$cmd" run --backend; ok "command '$cmd': fails" test "$rc" != 0
  has "command '$cmd': not configured" "$out" "FACTORY_BACKEND_TEST_CMD is not configured"
done
FACTORY_BACKEND_TEST_CMD="# unit tests
echo tested" run --backend; has "comment above a command: runs it" "$out" "tested"
FACTORY_BACKEND_TEST_CMD="echo tested
$(yes '# a comment that makes this command very long' | head -n 2000)" run --backend; has "very long command: runs it" "$out" "TESTS OK (9): 1 check(s) passed"
finish
