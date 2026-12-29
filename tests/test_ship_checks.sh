#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
command -v jq >/dev/null 2>&1 || { fail "jq is required"; finish; }
fake_gh_json
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
git checkout -q -b feat/9-demo; commit . work; git push -q origin feat/9-demo
echo '[{"number":5,"state":"OPEN","url":"u"}]' > "$TMP/gh/pr-list.json"
export FACTORY_CI_WAIT_SECONDS=0
# checks <json>: run the dry run for a PR with these checks, keep the CHECKS result.
checks() {
  printf '{"url":"u","headRefOid":"%s","state":"OPEN","isDraft":false,"baseRefName":"main","mergeable":"MERGEABLE","title":"t","body":"b","statusCheckRollup":%s}' "$(git rev-parse HEAD)" "$1" > "$TMP/gh/pr-view.json"
  out="$("$ROOT/skills/04-ship/issue-shipping/scripts/ship_pr.sh" 9 --dry-run 2>&1 | grep -E 'CHECKS|CI checks')"
}
run() { printf '{"name":"%s","conclusion":"%s","status":"COMPLETED"}' "$1" "$2"; }

checks '[]'
has "no checks: blocked, asks for CI" "$out" "FAIL  CHECKS: no CI checks ran on this PR; create a CI workflow"
checks "[$(run test SUCCESS)]"; eq "one passed: green" "$out" "  ok    CI checks green (1 passed)"
checks "[$(run test SUCCESS),$(run docs SKIPPED)]"; has "passed and skipped: green" "$out" "ok    CI checks green"
checks "[$(run docs SKIPPED)]"; has "only skipped: blocked" "$out" "FAIL  CHECKS: all 1 CI check(s) were skipped"
checks "[$(run test SUCCESS),$(run "unit tests" FAILURE)]"; has "one failed: blocked and named" "$out" "FAIL  CHECKS: not green: unit tests"
checks '[{"name":"test","conclusion":"","status":"IN_PROGRESS"}]'; has "running: blocked" "$out" "FAIL  CHECKS: not green: test"
checks '[{"context":"legacy","state":"SUCCESS"}]'; has "commit status passed: green" "$out" "ok    CI checks green"
checks '[{"context":"legacy","state":"PENDING"}]'; has "commit status pending: blocked" "$out" "not green: legacy"
checks 'null'; has "no check list: blocked" "$out" "FAIL  CHECKS"
finish
