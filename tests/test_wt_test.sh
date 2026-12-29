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
finish
