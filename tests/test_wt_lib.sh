#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# shellcheck source=../skills/04-ship/issue-solving/scripts/wt_lib.sh
. "$SK/wt_lib.sh"

new_repo "$TMP/r"
wt_init "$TMP/r/app"

eq "issue_num extracts leading digits" "$(issue_num 16)" "16"
eq "issue_num extracts digits from suffix" "$(issue_num 16b)" "16"
eq "issue_num non-numeric fallback" "$(issue_num abc)" "0"

eq "wt_dir formats worktree path" "$(wt_dir 16)" "$TMP/r/wt-16"
eq "state_dir formats state path" "$(state_dir 16)" "$TMP/cache/code-factory-wt/16"

# find_branch matches local feat/, fix/, fix/issue-, and remote origin/ prefixes
git -C "$TMP/r/app" branch feat/10-alpha
eq "find_branch local feat/<id>-" "$(find_branch "$TMP/r/app" 10)" "feat/10-alpha"

git -C "$TMP/r/app" branch fix/11-beta
eq "find_branch local fix/<id>-" "$(find_branch "$TMP/r/app" 11)" "fix/11-beta"

git -C "$TMP/r/app" branch fix/issue-12-gamma
eq "find_branch local fix/issue-<id>-" "$(find_branch "$TMP/r/app" 12)" "fix/issue-12-gamma"

git -C "$TMP/r/app" branch feat/13-remote-only
git -C "$TMP/r/app" push -q origin feat/13-remote-only
git -C "$TMP/r/app" branch -D feat/13-remote-only >/dev/null
eq "find_branch remote origin/feat/<id>-" "$(find_branch "$TMP/r/app" 13)" "feat/13-remote-only"

# fill_ports replaces both placeholders
export APP_PORT=20100 BACKEND_PORT=20101
eq "fill_ports substitutes ports" "$(fill_ports "http://127.0.0.1:{APP_PORT}->{BACKEND_PORT}")" "http://127.0.0.1:20100->20101"

# restore_other_testing_files restores only unrelated issue testing files
mkdir -p "$TMP/r/app/docs/testing/issue_9_manual_checks" "$TMP/r/app/docs/testing/issue_16_manual_checks"
echo "orig" > "$TMP/r/app/docs/testing/issue_9_manual_checks/report.md"
echo "mine" > "$TMP/r/app/docs/testing/issue_16_manual_checks/report.md"
git -C "$TMP/r/app" add -A && git -C "$TMP/r/app" commit -qm "testing files"
echo "dirty" > "$TMP/r/app/docs/testing/issue_9_manual_checks/report.md"
echo "updated" > "$TMP/r/app/docs/testing/issue_16_manual_checks/report.md"
restore_other_testing_files "$TMP/r/app" 16 >/dev/null
eq "other issue file restored" "$(cat "$TMP/r/app/docs/testing/issue_9_manual_checks/report.md")" "orig"
eq "current issue file preserved" "$(cat "$TMP/r/app/docs/testing/issue_16_manual_checks/report.md")" "updated"

finish
