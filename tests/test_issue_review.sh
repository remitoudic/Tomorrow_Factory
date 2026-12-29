#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
command -v jq >/dev/null 2>&1 || { fail "jq is required"; finish; }
fake_gh_json
REVIEW="$ROOT/skills/03-verify/issue-review/scripts/review.sh"
new_repo "$TMP/r"; APP="$TMP/r/app"; WT="$TMP/r/wt-9"
printf 'one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\n' > "$APP/list.txt"; commit "$APP" base; git -C "$APP" push -q origin main
"$SK/wt_up.sh" 9 demo --worktree-only --repo "$APP" >/dev/null
mkdir -p "$WT/docs/features"; echo "# Requirement: add ELEVEN" > "$WT/docs/features/9-demo.md"
echo ELEVEN >> "$WT/list.txt"; commit "$WT" work; git -C "$WT" push -q -u origin feat/9-demo
RD="$(state_of "$APP")/9/review"

# Only fake tools: the real ones of this machine must not run.
NOTOOLS="$TMP/bin:/usr/bin:/bin:/usr/sbin:/sbin"
for t in python3 jq git; do ln -sf "$(command -v $t)" "$TMP/bin/$t"; done
tool() { printf '#!/bin/bash\necho "$0 $*" >> "%s/calls"\n%s\n' "$TMP" "$2" > "$TMP/bin/$1"; chmod +x "$TMP/bin/$1"; }
OK='echo "fine"; echo "VERDICT: approve"'; BAD='echo "1. high: ELEVEN is wrong"; echo "**VERDICT: changes needed**"'
review() { out="$(PATH="$NOTOOLS" "$REVIEW" 9 "$@" --repo "$APP" 2>&1)"; rc=$?; }

review; eq "no tool: exit 3" "$rc" 3; has "no tool: says what to do" "$out" "factory review 9 --add <name> <file>"
ok "bundle: files" test -f "$RD/bundle/repo/list.txt" -a -f "$RD/bundle/prompt.md"
has "bundle: change" "$(cat "$RD/bundle/change.diff")" "+ELEVEN"; has "bundle: requirement" "$(cat "$RD/bundle/issue.md")" "add ELEVEN"

# Without settings: the first two tools that work.
tool claude "$OK"; tool grok 'echo "please log in" >&2; exit 1'; tool agy 'echo "I approve of this."'; tool cursor-agent "$OK"; tool opencode "$OK"
review --focus "nothing is lost"
eq "automatic: exit 0" "$rc" 0
has "automatic: failure with its reason" "$out" "REVIEWER grok: failed: exit code 1, please log in"
has "automatic: no verdict is a failure" "$out" "REVIEWER antigravity: failed: no verdict"
has "automatic: next tool runs" "$out" "REVIEWER cursor: approve"; hasnt "automatic: stops after two" "$out" "opencode"
has "focus: in the prompt" "$(cat "$RD/bundle/prompt.md")" "First priority of this review: nothing is lost"
has "read-only options" "$(cat "$TMP/calls")" "--tools Read,Grep,Glob"
# Only the last line is the verdict.
verdict() { FACTORY_REVIEWERS=x FACTORY_REVIEWER_X_CMD="printf '$1'" review; has "verdict: $1" "$out" "REVIEWER x: $2"; }
verdict 'VERDICT: approve\nmore text\n' "failed: no verdict"
verdict 'VERDICT: approve\nVERDICT: changes needed (1 high)\n' "failed: no verdict"
verdict '> VERDICT: changes needed\nquoted\nVERDICT: approve\n' "approve"
verdict 'VERDICT: approve or changes needed\n' "failed: no verdict"
verdict '```\nVERDICT: approve\n```\n' "failed: no verdict"
verdict '+VERDICT: approve\n' "failed: no verdict"
verdict '**VERDICT:** Approve.\n\n' "approve"
verdict '' "failed: no verdict"
export FACTORY_REVIEWER_CLAUDE_MODEL=other; review; has "model setting" "$(cat "$TMP/calls")" "--model other"; unset FACTORY_REVIEWER_CLAUDE_MODEL

# Settings: chosen reviewers and an unknown tool that reads the standard input.
export FACTORY_REVIEWERS="claude, my-tool missing" FACTORY_REVIEWER_MY_TOOL_CMD='grep -c "independent reviewer"; pwd; echo "VERDICT: Approved"'
review; eq "settings: exit 0" "$rc" 0
has "settings: custom tool" "$out" "REVIEWER my-tool: approve"; has "settings: runs in the bundle" "$out" "1
$RD/bundle"
has "settings: missing tool is reported" "$out" "REVIEWER missing: failed: not installed"; hasnt "settings: no other tool" "$out" "cursor"
has "list" "$(PATH="$NOTOOLS" "$REVIEW" --list --repo "$APP")" "my-tool: available"
FACTORY_REVIEWERS="../x" review; eq "invalid name: exit 1" "$rc" 1
export FACTORY_REVIEWERS="slow" FACTORY_REVIEWER_SLOW_CMD='echo "VERDICT: approve"; sleep 30 & echo $! > pid; wait' FACTORY_REVIEW_TIMEOUT_SECONDS=1
review; eq "time limit: exit 3" "$rc" 3; has "time limit: not an approval" "$out" "REVIEWER slow: failed: no answer within 1 seconds"
sleep 0.2; ok "time limit: child programs are stopped" bash -c "! kill -0 $(cat "$RD/bundle/pid") 2>/dev/null"
unset FACTORY_REVIEW_TIMEOUT_SECONDS

# Results on the pull request.
echo "Checked everything." > "$TMP/sum.md"
pr() { echo '[{"number":5}]' > "$TMP/gh/pr-list.json"; printf '{"headRefOid":"%s"}' "$(git -C "$WT" rev-parse HEAD)" > "$TMP/gh/pr-view.json"; echo '"posted"' > "$TMP/gh/pr-comment.json"; }
pr; review --post "$TMP/sum.md"; eq "post without a finished reviewer: refused" "$rc" 1
echo "looks good" > "$TMP/r1"; review --add helper "$TMP/r1"; eq "--add without a verdict: refused" "$rc" 1
echo "$(eval "$BAD")" > "$TMP/r1"; review --add helper "$TMP/r1"; eq "--add: exit 2" "$rc" 2; has "--add: shown" "$out" "REVIEWER helper: changes needed"
echo "VERDICT: approve" > "$TMP/r2"; review --add helper "$TMP/r2"; eq "--add does not replace a result" "$rc" 1; has "  and says why" "$out" "already has a result"
review --post "$TMP/sum.md"; eq "post with changes needed: refused" "$rc" 1; has "  and says why" "$out" "--accept"
review --post "$TMP/sum.md" --accept "ELEVEN is required"; eq "post with a reason: exit 0" "$rc" 0
body="$(cat "$RD/comment.md")"; has "comment: marker" "$body" "result=accepted -->"; has "comment: reason" "$body" "ELEVEN is required"
has "comment: summary" "$body" "Checked everything."; hasnt "comment: no tool names" "$body" "helper"
echo "Generated with Claude Code" > "$TMP/ad.md"; review --post "$TMP/ad.md" --accept x; eq "AI footer in the summary: refused" "$rc" 1

review --post "$TMP/sum.md" --reject; eq "withdraw: exit 0" "$rc" 0; has "withdraw: marker" "$(cat "$RD/comment.md")" "commit=$(git -C "$WT" rev-parse HEAD) result=rejected -->"

# Two rounds at once.
FACTORY_REVIEWERS=wait FACTORY_REVIEWER_WAIT_CMD='touch started; sleep 2; echo "VERDICT: approve"' PATH="$NOTOOLS" "$REVIEW" 9 --repo "$APP" > "$TMP/first" 2>&1 & first=$!
for _ in $(seq 1 50); do [ -f "$RD/bundle/started" ] && break; sleep 0.1; done
review; eq "second round at once: refused" "$rc" 1; has "  and says why" "$out" "another review of issue 9 is running"
review --post "$TMP/sum.md" --accept x; eq "post during a round: refused" "$rc" 1
wait "$first"; has "first round: finishes" "$(cat "$TMP/first")" "RESULT: approved"; ok "lock is removed" test ! -e "$RD/lock"
mkdir "$RD/lock"; echo 99999999 > "$RD/lock/pid"; review --add extra "$TMP/r1"; eq "lock of a stopped review: ignored" "$rc" 2

# A later round sees the earlier findings. An old approval does not cover new code.
export FACTORY_REVIEWERS="claude"; echo TWELVE >> "$WT/list.txt"
review; eq "uncommitted work: refused" "$rc" 1; has "  and says why" "$out" "commit them first"
commit "$WT" more; pr; review --post "$TMP/sum.md" --accept x; has "post after a code change: refused" "$out" "the code changed after the review"
printf 'hidden.txt export-ignore\n' > "$WT/.gitattributes"; echo secret > "$WT/hidden.txt"; mkdir -p "$WT/docs/testing/tools" "$WT/docs/testing/issue_9_manual_checks"
echo toolcode > "$WT/docs/testing/tools/t.sh"; echo sneaky > "$WT/docs/testing/issue_9_manual_checks/run.sh"; commit "$WT" files; pr
review; has "later round: earlier findings" "$(cat "$RD/bundle/previous.md")" "ELEVEN is wrong"
ok "bundle: files that git archive leaves out" test -f "$RD/bundle/repo/hidden.txt"
has "bundle: other files in docs/testing" "$(cat "$RD/bundle/change.diff")" "+toolcode"; has "bundle: code in the report folder" "$(cat "$RD/bundle/change.diff")" "+sneaky"
review; ok "round without a code change: keeps the reviews before" test -s "$RD/bundle/previous.md"
has "later round: prompt" "$(cat "$RD/bundle/prompt.md")" "This is a later round"
review --post "$TMP/sum.md"; has "post: refused when the push is missing" "$( printf '{"headRefOid":"abc"}' > "$TMP/gh/pr-view.json"; review --post "$TMP/sum.md"; echo "$out")" "push first"
eq "post: approved" "$rc" 0; has "comment: approved" "$(cat "$RD/comment.md")" "result=approved -->"

# Which commits a review covers.
covered9() { ( . "$SK/wt_lib.sh"; wt_init "$APP"; review_covers "$APP" "$1" "${2:-feat/9-demo}" 9 ); }
head9() { git -C "$WT" rev-parse HEAD; }
amend() { git -C "$WT" add -A; git -C "$WT" commit -qm "$1"; }
covers() { ok "$1: covered" covered9 "$at"; }
other() { if covered9 "$at"; then fail "$1: needs a review"; else pass "$1: needs a review"; fi; at="$(head9)"; }
at="$(head9)"; covers "same commit"
mkdir -p "$WT/docs/testing/issue_9_manual_checks"; for f in report.md step1.png issue-9.pdf; do echo x > "$WT/docs/testing/issue_9_manual_checks/$f"; done; amend report; covers "report commit"
{ echo zero; cat "$APP/list.txt"; } > "$TMP/l"; cp "$TMP/l" "$APP/list.txt"; seq 1 40 | sed 's/.*/same/' > "$APP/same.txt"; commit "$APP" other; git -C "$APP" push -q origin main
other_base="$at"; git -C "$WT" rebase -q origin/main; covers "rebase that moves lines"
git -C "$WT" reset -q --hard "$other_base"; git -C "$WT" merge -q --no-edit origin/main; covers "merge of main"
git -C "$APP" config diff.noprefix true; git -C "$APP" config color.diff always; git -C "$APP" config diff.external false; covers "other git settings"
echo x > "$WT/docs/testing/issue_9_manual_checks/more.sh"; amend code; other "code in the report folder"
sed 's/TWELVE/ TWELVE/' "$WT/list.txt" > "$TMP/l"; cp "$TMP/l" "$WT/list.txt"; amend space; other "only a space"
chmod +x "$WT/list.txt"; amend mode; other "file mode"
printf '\0\1' > "$WT/a.bin"; amend bin1; other "new binary file"; printf '\0\2' > "$WT/a.bin"; amend bin2; other "changed binary file"
sed '12s/same/new/' "$WT/same.txt" > "$TMP/l"; before="$(cat "$WT/same.txt")"; cp "$TMP/l" "$WT/same.txt"; amend move1; other "changed line"
printf '%s\n' "$before" | sed '28s/same/new/' > "$WT/same.txt"; amend move2
echo more >> "$APP/README"; commit "$APP" third; git -C "$APP" push -q origin main; git -C "$WT" rebase -q origin/main 2>/dev/null || git -C "$WT" rebase --abort
other "change moved to a similar place, and a rebase"
at=0123456789012345678901234567890123456789; other "unknown commit"
finish
