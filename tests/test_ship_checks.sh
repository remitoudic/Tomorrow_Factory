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
run() { printf '{"__typename":"CheckRun","workflowName":"CI","name":"%s","conclusion":"%s","status":"COMPLETED"}' "$1" "$2"; }
STATUS='{"__typename":"StatusContext","context":"vercel","state":"%s"}'
echo '[]' > "$TMP/gh/run-list.json"

checks '[]'
has "no checks: blocked, asks for CI" "$out" "FAIL  CHECKS: no CI checks ran on this PR; create a CI workflow"
checks "[$(run test SUCCESS)]"; eq "one passed: green" "$out" "  ok    CI checks green (1 passed)"
checks "[$(run test SUCCESS),$(run docs SKIPPED)]"; has "passed and skipped: green" "$out" "ok    CI checks green"
checks "[$(run docs SKIPPED)]"; has "only skipped: blocked" "$out" "FAIL  CHECKS: all 1 CI check(s) were skipped"
checks "[$(run test SUCCESS),$(run "unit tests" FAILURE)]"; has "one failed: blocked and named" "$out" "FAIL  CHECKS: not green: unit tests"
checks '[{"workflowName":"CI","name":"test","conclusion":"","status":"IN_PROGRESS"}]'; has "running: blocked" "$out" "FAIL  CHECKS: not green: test"
checks "[$(printf "$STATUS" SUCCESS)]"; has "only a deployment status: blocked, asks for CI" "$out" "FAIL  CHECKS: no CI checks ran on this PR"
checks '[{"__typename":"CheckRun","workflowName":"","name":"other app","conclusion":"SUCCESS"}]'; has "only a check of another app: blocked" "$out" "FAIL  CHECKS: no CI checks ran on this PR"
checks "[$(run test SUCCESS),$(printf "$STATUS" SUCCESS)]"; has "CI and deployment status passed: green" "$out" "ok    CI checks green (1 passed)"
checks "[$(run test SUCCESS),$(printf "$STATUS" PENDING)]"; has "deployment status pending: blocked" "$out" "not green: vercel"
checks "[$(run test SUCCESS),$(run '\ntest two' FAILURE)]"; has "failed check with a newline in its name: blocked" "$out" "FAIL  CHECKS: not green: test two"
checks "[$(run test SUCCESS),$(run '  ' FAILURE)]"; has "failed check with a blank name: blocked" "$out" "FAIL  CHECKS: not green"
checks 'null'; has "no check list: blocked" "$out" "FAIL  CHECKS"

# Workflow runs of the head commit.
wfrun() { printf '{"databaseId":%s,"workflowDatabaseId":1,"workflowName":"Tests","event":"pull_request","status":"%s","conclusion":"%s"}' "$1" "$2" "$3"; }
runs() { echo "$1" > "$TMP/gh/run-list.json"; checks "[$(run lint SUCCESS)]"; }
runs "[$(wfrun 1 queued "")]"; has "queued workflow without a check: blocked and named" "$out" "FAIL  CHECKS: workflow not finished or failed: Tests"
runs "[$(wfrun 1 completed startup_failure)]"; has "workflow that could not start: blocked" "$out" "FAIL  CHECKS: workflow not finished or failed: Tests"
runs "[$(wfrun 2 completed success),$(wfrun 1 completed cancelled)]"; has "older cancelled run, newer passed: green" "$out" "ok    CI checks green"
for old in "queued:" "completed:failure" "completed:startup_failure"; do
  runs "[$(wfrun 2 completed skipped),$(wfrun 1 "${old%:*}" "${old#*:}")]"
  has "older run $old, newer skipped: blocked" "$out" "FAIL  CHECKS: workflow not finished or failed: Tests"
done
runs "[$(wfrun 2 completed success),$(wfrun 1 in_progress "")]"; has "older run unfinished, newer passed: blocked" "$out" "FAIL  CHECKS: workflow not finished"
runs "[$(wfrun 2 completed skipped),$(wfrun 1 completed success)]"; has "older run passed, newer skipped: green" "$out" "ok    CI checks green"
runs "[$(wfrun 1 completed skipped)]"; has "only a skipped run: no effect" "$out" "ok    CI checks green"
FACTORY_CI_WAIT_SECONDS=08 checks "[$(run lint SUCCESS)]"; has "waiting time with a leading zero: accepted" "$out" "ok    CI checks green"
rm "$TMP/gh/run-list.json"; checks "[$(run lint SUCCESS)]"; has "unreadable workflow runs: blocked" "$out" "FAIL  CHECKS: could not read workflow runs"
echo '[]' > "$TMP/gh/run-list.json"

# Optional workflows.
opt() { printf '{"__typename":"CheckRun","workflowName":"Slow OS","name":"test-slow","conclusion":"%s","status":"x"}' "$1"; }
slow() { printf '[{"databaseId":7,"workflowDatabaseId":2,"workflowName":"Slow OS","event":"pull_request","status":"%s","conclusion":"%s"}]' "$1" "$2" > "$TMP/gh/run-list.json"; }
for c in ":queued:" ":in_progress:" "CANCELLED:completed:failure" "CANCELLED:completed:cancelled"; do
  r="${c#*:}"; slow "${r%:*}" "${r#*:}"
  FACTORY_OPTIONAL_WORKFLOWS="Other, Slow OS" checks "[$(run test SUCCESS),$(opt "${c%%:*}")]"; eq "optional $c: green" "$out" "  ok    CI checks green (1 passed; not waited for: test-slow)"
  checks "[$(run test SUCCESS),$(opt "${c%%:*}")]"; has "same without the setting: blocked" "$out" "FAIL  CHECKS: not green: test-slow"
  FACTORY_OPTIONAL_WORKFLOWS="Slow" checks "[$(run test SUCCESS),$(opt "${c%%:*}")]"; has "part of a name: blocked" "$out" "FAIL  CHECKS: not green: test-slow"
done
export FACTORY_OPTIONAL_WORKFLOWS="Slow OS"
for c in FAILURE TIMED_OUT ACTION_REQUIRED; do slow completed failure; checks "[$(run test SUCCESS),$(opt $c)]"; has "optional $c: blocked" "$out" "FAIL  CHECKS: not green: test-slow"; done
slow completed startup_failure; checks "[$(run test SUCCESS)]"; has "optional workflow cannot start: blocked" "$out" "FAIL  CHECKS: workflow not finished or failed: Slow OS"
slow completed success; checks "[$(opt SUCCESS)]"; has "only an optional check: is no CI" "$out" "FAIL  CHECKS: no CI checks ran on this PR"
checks "[$(run test SUCCESS),$(opt SUCCESS)]"; eq "optional passed too: green" "$out" "  ok    CI checks green (1 passed)"
slow queued ""; checks "[$(run test SUCCESS)]"; eq "optional workflow queued without a check: green and named" "$out" "  ok    CI checks green (1 passed; not waited for: Slow OS)"
for c in failure timed_out action_required; do
  slow completed $c; for o in "" ",$(opt "")" ",$(opt SUCCESS)"; do checks "[$(run test SUCCESS)$o]"; has "optional run $c, check '${o:+$(printf %s "$o" | sed 's/.*"conclusion":"\([A-Z]*\)".*/\1/')}' not failed: blocked" "$out" "FAIL  CHECKS: workflow not finished or failed: Slow OS"; done
done
slow queued ""
runs "[$(wfrun 1 queued "")]"; has "another workflow queued: blocked" "$out" "FAIL  CHECKS: workflow not finished or failed: Tests"
checks "[$(run test ""),$(opt "")]"; has "required check running: blocked, only it is named" "$out" "FAIL  CHECKS: not green: test"; hasnt "  and not the optional one" "$out" "test-slow"
unset FACTORY_OPTIONAL_WORKFLOWS; echo '[]' > "$TMP/gh/run-list.json"

# Checks that register late: the second read returns $TMP/later.json.
mv "$TMP/bin/gh" "$TMP/bin/gh-json"
cat > "$TMP/bin/gh" <<GH
#!/bin/bash
case "\$*" in *statusCheckRollup*)
  [ ! -f "$TMP/read-once" ] || [ ! -f "$TMP/later.json" ] || cp "$TMP/later.json" "$TMP/gh/pr-view.json"
  touch "$TMP/read-once" ;;
esac
exec "$TMP/bin/gh-json" "\$@"
GH
chmod +x "$TMP/bin/gh"
export FACTORY_CI_WAIT_SECONDS=4
# late <first> <later>
late() { rm -f "$TMP/read-once" "$TMP/later.json"; FACTORY_CI_WAIT_SECONDS=0 checks "$2"; mv "$TMP/gh/pr-view.json" "$TMP/later.json"; rm -f "$TMP/read-once"; checks "$1"; }
late "[$(run lint SUCCESS)]" "[$(run lint SUCCESS),{\"workflowName\":\"CI\",\"name\":\"test\",\"conclusion\":\"\"}]"
has "pending check registers late: blocked" "$out" "FAIL  CHECKS: not green: test"
late "[$(run lint SUCCESS)]" "[$(run lint SUCCESS),$(run test FAILURE)]"
has "failed check registers late: blocked" "$out" "FAIL  CHECKS: not green: test"
late "[]" "[$(run test SUCCESS)]"
has "first check registers late: green" "$out" "ok    CI checks green (1 passed)"
FACTORY_CI_WAIT_SECONDS=soon "$ROOT/skills/04-ship/issue-shipping/scripts/ship_pr.sh" 9 --dry-run >"$TMP/out" 2>&1; ok "invalid waiting time: fails" test "$?" != 0
finish
