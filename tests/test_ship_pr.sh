#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
command -v jq >/dev/null 2>&1 || { fail "jq is required"; finish; }
fake_gh_json
export FACTORY_CI_WAIT_SECONDS=0

SHIP="$ROOT/skills/04-ship/issue-shipping/scripts/ship_pr.sh"

new_repo "$TMP/r"
APP="$TMP/r/app"
WT="$TMP/r/wt-9"

# Include a deploy workflow on main so we can also exercise DEPLOY_RUNNING.
mkdir -p "$APP/.github/workflows"
echo "name: Deploy" > "$APP/.github/workflows/deploy.yml"
git -C "$APP" add -A && git -C "$APP" commit -qm "add deploy workflow"
git -C "$APP" push -q origin main

# Provision worktree wt-9 on feat/9-demo with valid spec, report, and PDF.
"$SK/wt_up.sh" 9 demo --worktree-only --repo "$APP" >/dev/null
mkdir -p "$WT/docs/features" "$WT/docs/testing/issue_9_manual_checks"
cat > "$WT/docs/features/9-demo.md" <<'EOF'
# 9. Demo
#### End-to-end tests
Not applicable: CLI test.
EOF
touch "$WT/docs/testing/issue_9_manual_checks/issue-9.pdf" "$WT/docs/testing/issue_9_manual_checks/step1.png"
cat > "$WT/docs/testing/issue_9_manual_checks/report.md" <<'EOF'
## Manual Verification for Issue #9

All steps passed.

**Verification PDF:** [issue-9.pdf](https://github.com/example/repo/blob/feat/9-demo/docs/testing/issue_9_manual_checks/issue-9.pdf)

### 1. Demo step
- **Result:** Passed.

![1. Demo step](docs/testing/issue_9_manual_checks/step1.png)
EOF
git -C "$WT" add -f docs/testing/issue_9_manual_checks/issue-9.pdf
git -C "$WT" add -A
git -C "$WT" commit -qm "feat(demo): implement issue 9"
git -C "$WT" push -q -u origin feat/9-demo

for p in admin write read none; do gh_permission "$p-user" "$p"; done; gh_permission writer2 write
# review <login> <result> [<commit>]: a review comment for the current code.
review() {
  local commit="${3:-$(git -C "$WT" rev-parse HEAD)}"
  printf '{"authorAssociation":"MEMBER","author":{"login":"%s"},"body":"<!-- factory-review commit=%s result=%s -->\\nok"}' "$1" "$commit" "$2"
}
comments() { jq ".comments = [$1]" "$TMP/gh/pr-view.json" > "$TMP/gh/pr-view.tmp" && mv "$TMP/gh/pr-view.tmp" "$TMP/gh/pr-view.json"; }

write_gh_ok() {
  local sha
  sha="$(git -C "$WT" rev-parse HEAD)"
  echo '[{"number":5,"state":"OPEN","url":"https://github.com/example/repo/pull/5"}]' > "$TMP/gh/pr-list.json"
  cat > "$TMP/gh/pr-view.json" <<EOF
{
  "url": "https://github.com/example/repo/pull/5",
  "headRefOid": "$sha",
  "state": "OPEN",
  "isDraft": false,
  "baseRefName": "main",
  "reviewDecision": "APPROVED",
  "mergeable": "MERGEABLE",
  "title": "feat(demo): add demo",
  "body": "Reference: Issue #9",
  "statusCheckRollup": [{"workflowName":"CI","name":"validate","conclusion":"SUCCESS","status":"COMPLETED"}]
}
EOF
  cat > "$TMP/gh/issue-view.json" <<'EOF'
{
  "title": "Demo issue",
  "state": "OPEN",
  "comments": [{"body": "Manual Verification for Issue #9\nAll steps passed."}]
}
EOF
  echo '[]' > "$TMP/gh/run-list.json"
  comments "$(review admin-user approved)"
}

run_dry() {
  out="$("$SHIP" 9 --dry-run --repo "$APP" 2>&1)"
  rc=$?
}

# 1. All gates pass
write_gh_ok
run_dry
eq "all gates pass: exit 0" "$rc" 0
has "all gates pass: summary" "$out" "ALL GATES PASS"
ok "dry run: sets no status" test ! -f "$TMP/gh/statuses"
# A status of an older result does not count as a CI check. The REVIEW gate reads the review.
for s in PENDING FAILURE SUCCESS; do
  jq --arg s $s '.statusCheckRollup += [{"__typename":"StatusContext","context":"independent-review","state":$s}]' "$TMP/gh/pr-view.json" > "$TMP/w" && mv "$TMP/w" "$TMP/gh/pr-view.json"
  run_dry; has "review status $s: no effect on CI" "$out" "ok    CI checks green (1 passed)"; write_gh_ok
done

# 1b. A posted report sets the review status on its commit.
echo '{"nameWithOwner":"example/repo"}' > "$TMP/gh/repo-view.json"; : > "$TMP/gh/api---paginate.json"
echo '"https://github.com/example/repo/issues/9#issuecomment-5"' > "$TMP/gh/issue-comment.json"
post() { rm -f "$TMP/gh/statuses"; out="$(cd "$WT" && "$SK/post_report.sh" 9 docs/testing/issue_9_manual_checks 2>&1)"; status="$(cat "$TMP/gh/statuses" 2>/dev/null)"; }
sha="$(git -C "$WT" rev-parse HEAD)"
post; has "report posted" "$out" "issuecomment-5"; eq "report: status approved" "$status" "$sha -f state=success -f context=independent-review -f description=Approved"
comments "$(review admin-user rejected)"; post; has "report: status rejected" "$status" "$sha -f state=failure"
comments "$(review admin-user approved "$(git -C "$APP" rev-parse main)")"; post; eq "report, review of other code: no status" "$status" ""
# withdraw: what another session does at this moment.
withdraw() { echo "sed 's/result=approved/result=rejected/' '$TMP/gh/pr-view.json' > '$TMP/w2' && cp '$TMP/w2' '$TMP/gh/pr-view.json'"; }
comments "$(review admin-user approved)"; withdraw > "$TMP/gh/on-status"; post; has "withdrawn while the report sets the status: failure comes last" "$(tail -n 1 <<< "$status")" "state=failure"
comments ""; post; eq "report without a review: no status" "$status" ""; hasnt "  and no warning" "$out" "WARN: could not"
comments "$(review read-user approved)"; post; eq "report, approval of a stranger: no status" "$status" ""

# 2. STATE fails when issue verification comment is missing
write_gh_ok
echo '{"title":"Demo issue","state":"OPEN","comments":[]}' > "$TMP/gh/issue-view.json"
run_dry
eq "STATE fails: exit 1" "$rc" 1
has "STATE fails: named" "$out" "FAIL  STATE:"

# 3. REVIEW fails when changes are requested
write_gh_ok
jq '.reviewDecision = "CHANGES_REQUESTED"' "$TMP/gh/pr-view.json" > "$TMP/gh/pr-view.tmp" && mv "$TMP/gh/pr-view.tmp" "$TMP/gh/pr-view.json"
run_dry
eq "REVIEW fails: exit 1" "$rc" 1
has "REVIEW fails: named" "$out" "FAIL  REVIEW:"

# 3a. Texts that are longer than the buffer of a pipe
write_gh_ok
yes 'one more line of a long issue' | head -n 20000 > "$TMP/long.txt"  # Too long for an argument on Linux.
jq --rawfile more "$TMP/long.txt" '.comments[0].body += "\n" + $more' "$TMP/gh/issue-view.json" > "$TMP/gh/issue-view.tmp" && mv "$TMP/gh/issue-view.tmp" "$TMP/gh/issue-view.json" \
  || fail "long issue: could not be prepared"
run_dry; eq "long issue: exit 0" "$rc" 0
cp -R "$ROOT/skills" "$TMP/skills"
printf '#!/bin/bash\necho "PREFLIGHT OK"; yes "one more line of the preflight" | head -n 20000\n' > "$TMP/skills/04-ship/issue-solving/scripts/wt_preflight.sh"
write_gh_ok; out="$("$TMP/skills/04-ship/issue-shipping/scripts/ship_pr.sh" 9 --dry-run --repo "$APP" 2>&1)"; has "long preflight output: gate is open" "$out" "ok    preflight"

MAINSHA="$(git -C "$APP" rev-parse main)"
# 3b. The independent review must cover the current code
blocked() { run_dry; eq "$1: exit 1" "$rc" 1; has "$1: named" "$out" "FAIL  REVIEW: $2"; has "$1: resume step" "$out" "NEXT=phase2-review"; }
write_gh_ok; comments ""; blocked "no review" "no independent review on the PR"
comments "$(review read-user approved),$(review none-user approved)"; blocked "review of a stranger" "no independent review on the PR"
comments "$(review admin-user approved $MAINSHA)"; blocked "review of other code" "the code changed after the independent review"
comments "$(review admin-user maybe)"; blocked "unknown result" "no independent review on the PR"
comments "$(review admin-user approved),$(review admin-user rejected)"; blocked "withdrawn approval" "the independent review asks for changes"
comments "$(review admin-user rejected),$(review admin-user approved)"; run_dry; eq "approved after a rejection: exit 0" "$rc" 0
comments '{"author":{"login":"admin-user"},"body":"I quote: <!-- factory-review commit=0 result=approved -->"}'; blocked "quoted marker" "no independent review on the PR"
comments "$(review admin-user approved $MAINSHA),$(review write-user accepted),$(review read-user approved $MAINSHA)"; run_dry
eq "newer review with accepted remarks: exit 0" "$rc" 0; has "newer review with accepted remarks: shown" "$out" "open remarks accepted on the PR"
comments '{"author":{"login":"admin-user"},"body":"before"},'"$(review admin-user approved)"',{"author":null,"body":"Phase 2 Complete"}'; run_dry; eq "between ordinary comments: exit 0" "$rc" 0
comments "$(review write-user approved)"; run_dry; eq "write permission: exit 0" "$rc" 0
comments "$(review write-user approved),$(review read-user rejected)"; run_dry; eq "rejection of a stranger does not count: exit 0" "$rc" 0
comments "$(review write-user rejected),$(review read-user approved)"; blocked "approval of a stranger after a rejection" "the independent review asks for changes"
comments "$(review nobody approved)"; blocked "permission cannot be read" "could not read the independent review"
gone="$TMP/gh/api-repos/{owner}/{repo}/collaborators/gone"; mkdir -p "$gone"; echo "gh: gone is not a user (HTTP 404)" > "$gone/permission.json.err"
comments "$(review writer2 approved),$(review gone rejected)"; run_dry; eq "deleted account does not count: exit 0" "$rc" 0
comments "$(review ../../x approved)"; blocked "login with a path" "no independent review on the PR"

# 4. WORKTREE fails when untracked file exists
write_gh_ok
touch "$WT/dirty.tmp"
run_dry
rm -f "$WT/dirty.tmp"
eq "WORKTREE fails: exit 1" "$rc" 1
has "WORKTREE fails: named" "$out" "FAIL  WORKTREE:"

# 5. BEHIND fails when origin/main advances
write_gh_ok
commit "$APP" ahead
git -C "$APP" push -q origin main
run_dry
eq "BEHIND fails: exit 1" "$rc" 1
has "BEHIND fails: named" "$out" "FAIL  BEHIND:"
git -C "$WT" rebase -q origin/main
git -C "$WT" push -q --force-with-lease origin feat/9-demo

# 6. REPORT fails when report.md marks a step Failed
write_gh_ok
sed 's/Passed\./Failed./' "$WT/docs/testing/issue_9_manual_checks/report.md" > "$WT/docs/testing/issue_9_manual_checks/report.tmp"
mv "$WT/docs/testing/issue_9_manual_checks/report.tmp" "$WT/docs/testing/issue_9_manual_checks/report.md"
git -C "$WT" add docs/testing/issue_9_manual_checks/report.md
git -C "$WT" commit -qm "docs(testing): mark failed"
git -C "$WT" push -q origin feat/9-demo
write_gh_ok
run_dry
eq "REPORT fails: exit 1" "$rc" 1
has "REPORT fails: named" "$out" "FAIL  REPORT:"
sed 's/Failed\./Passed./' "$WT/docs/testing/issue_9_manual_checks/report.md" > "$WT/docs/testing/issue_9_manual_checks/report.tmp"
mv "$WT/docs/testing/issue_9_manual_checks/report.tmp" "$WT/docs/testing/issue_9_manual_checks/report.md"
git -C "$WT" add docs/testing/issue_9_manual_checks/report.md
git -C "$WT" commit -qm "docs(testing): restore passed"
git -C "$WT" push -q origin feat/9-demo

# 7. PREFLIGHT fails when PR body has auto-closing keyword
write_gh_ok
jq '.body = "Closes #9"' "$TMP/gh/pr-view.json" > "$TMP/gh/pr-view.tmp" && mv "$TMP/gh/pr-view.tmp" "$TMP/gh/pr-view.json"
run_dry
eq "PREFLIGHT fails: exit 1" "$rc" 1
has "PREFLIGHT fails: named" "$out" "FAIL  PREFLIGHT:"

# 8. CHECKS fails when a check fails
write_gh_ok
jq '.statusCheckRollup = [{"workflowName":"CI","name":"validate","conclusion":"FAILURE","status":"COMPLETED"}]' "$TMP/gh/pr-view.json" > "$TMP/gh/pr-view.tmp" && mv "$TMP/gh/pr-view.tmp" "$TMP/gh/pr-view.json"
run_dry
eq "CHECKS fails: exit 1" "$rc" 1
has "CHECKS fails: named" "$out" "FAIL  CHECKS:"

# 9. MERGEABLE fails when PR is conflicting
write_gh_ok
jq '.mergeable = "CONFLICTING"' "$TMP/gh/pr-view.json" > "$TMP/gh/pr-view.tmp" && mv "$TMP/gh/pr-view.tmp" "$TMP/gh/pr-view.json"
run_dry
eq "MERGEABLE fails: exit 1" "$rc" 1
has "MERGEABLE fails: named" "$out" "FAIL  MERGEABLE:"

# 10. DEPLOY_RUNNING fails when a deployment is in progress
write_gh_ok
echo '[{"status":"in_progress","url":"https://github.com/example/repo/actions/runs/1"}]' > "$TMP/gh/run-list.json"
run_dry
eq "DEPLOY_RUNNING fails: exit 1" "$rc" 1
has "DEPLOY_RUNNING fails: named" "$out" "FAIL  DEPLOY_RUNNING:"


# 11. The checks are read again just before the merge
write_gh_ok
mv "$TMP/bin/gh" "$TMP/bin/gh-json"
cat > "$TMP/bin/gh" <<GH
#!/bin/bash
f="$TMP/gh/pr-view.json"
case "\$*" in
  "pr merge"*) [ ! -f "$TMP/merge-later" ] || { . "$TMP/merge-later"; rm "$TMP/merge-later"; exit 1; }; echo "\$*" > "$TMP/merged"; jq '.state = "MERGED" | .mergeCommit = {oid: "abc"}' "\$f" > "\$f.tmp"; mv "\$f.tmp" "\$f"; exit 0 ;;
  *statusCheckRollup*) [ -f "$TMP/read-once" ] || { touch "$TMP/read-once"; exec "$TMP/bin/gh-json" "\$@"; }
    [ ! -f "$TMP/fail-late" ] || { jq '.statusCheckRollup[0].conclusion = "FAILURE"' "\$f" > "\$f.tmp"; mv "\$f.tmp" "\$f"; } ;;
esac
exec "$TMP/bin/gh-json" "\$@"
GH
chmod +x "$TMP/bin/gh"
touch "$TMP/fail-late"
out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; rc=$?
eq "check fails after the gate: exit 1" "$rc" 1
has "check fails after the gate: the gate had passed" "$out" "ok    CI checks green"
ok "check fails after the gate: not merged" test ! -f "$TMP/merged"
rm "$TMP/fail-late"; write_gh_ok
cp "$TMP/bin/gh" "$TMP/bin/gh-late"; rm -f "$TMP/read-once"
cat > "$TMP/bin/gh" <<GH
#!/bin/bash
case "\$*" in *"json comments"*"factory-review"*) [ ! -f "$TMP/review-read" ] || jq '.comments[0].body |= sub("approved"; "rejected")' "$TMP/gh/pr-view.json" > "$TMP/w" && [ ! -f "$TMP/review-read" ] || cp "$TMP/w" "$TMP/gh/pr-view.json" ;;
  *statusCheckRollup*) touch "$TMP/review-read" ;; esac
exec "$TMP/bin/gh-late" "\$@"
GH
chmod +x "$TMP/bin/gh"; out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; rc=$?
eq "review withdrawn after the gate: exit 1" "$rc" 1; has "review withdrawn after the gate: named" "$out" "the independent review changed"; ok "review withdrawn after the gate: not merged" test ! -f "$TMP/merged"
has "review withdrawn after the gate: the status is failure" "$(tail -n 1 "$TMP/gh/statuses")" "state=failure"
mv "$TMP/bin/gh-late" "$TMP/bin/gh"; write_gh_ok; touch "$TMP/merge-later"
out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; rc=$?
eq "all green, GitHub sees the status late: exit 0" "$rc" 0
has "all green: sets the review status" "$(cat "$TMP/gh/statuses")" "$(git -C "$WT" rev-parse HEAD) -f state=success -f context=independent-review"
has "all green: merges the checked commit" "$(cat "$TMP/merged" 2>/dev/null)" "--squash --match-head-commit $(git -C "$WT" rev-parse HEAD)"
last_status() { tail -n 1 "$TMP/gh/statuses"; }
ship() { rm -f "$TMP/merged" "$TMP/gh/statuses"; out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; rc=$?; }
write_gh_ok; withdraw > "$TMP/gh/on-status"; ship
eq "withdrawn while the status is set: exit 1" "$rc" 1; ok "  and not merged" test ! -f "$TMP/merged"; has "  and the status is failure" "$(last_status)" "state=failure"
write_gh_ok; withdraw > "$TMP/merge-later"; ship
eq "withdrawn between two attempts: exit 1" "$rc" 1; ok "  and not merged" test ! -f "$TMP/merged"; has "  and the status is failure" "$(last_status)" "state=failure"
write_gh_ok; echo "touch '$TMP/fail-late'" > "$TMP/merge-later"; ship; rm "$TMP/fail-late"
eq "check fails between two attempts: exit 1" "$rc" 1; ok "  and not merged" test ! -f "$TMP/merged"; has "  and says why" "$out" "FAIL  CHECKS: not green: validate"
write_gh_ok; comments "$(review admin-user rejected)"; ship; eq "rejected: exit 1" "$rc" 1; has "  and the status is failure" "$(last_status)" "state=failure"
rm -f "$TMP/merged"; write_gh_ok; touch "$TMP/gh/statuses.err" "$TMP/merge-later"
out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; rc=$?
eq "status refused and merge refused: exit 1" "$rc" 1; has "  and says why" "$out" "could not set the status independent-review"; ok "  and does not try again" test ! -f "$TMP/merged"
write_gh_ok; out="$(FACTORY_DEPLOY_WORKFLOW=none.yml "$SHIP" 9 --repo "$APP" 2>&1)"; eq "status refused, not required: merged" "$?" 0
finish
