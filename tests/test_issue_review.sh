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
access() { printf '{"viewerPermission":"%s"}' "$1" > "$TMP/gh/repo-view.json"; }; access WRITE
AUTHOR="Claude Opus 5.6"
review() { out="$(PATH="$NOTOOLS" "$REVIEW" 9 "$@" ${AUTHOR:+--author "$AUTHOR"} --repo "$APP" 2>&1)"; rc=$?; }
export FACTORY_REVIEWER_MY_TOOL_MODEL=other-1 FACTORY_REVIEWER_X_MODEL=other-1 FACTORY_REVIEWER_SLOW_MODEL=other-1 FACTORY_REVIEWER_WAIT_MODEL=other-1

review; eq "no tool: exit 3" "$rc" 3; has "no tool: says what to do" "$out" "factory review 9 --add <name> <model> <file>"
ok "bundle: files" test -f "$RD/bundle/repo/list.txt" -a -f "$RD/bundle/prompt.md"
has "bundle: change" "$(cat "$RD/bundle/change.diff")" "+ELEVEN"; has "bundle: requirement" "$(cat "$RD/bundle/issue.md")" "add ELEVEN"

# Without settings: the first two tools that work.
tool claude "$OK"; tool grok 'echo "please log in" >&2; exit 1'; tool agy 'echo "I approve of this."'; tool cursor-agent "$OK"; tool opencode "$OK"
export FACTORY_REVIEWER_CURSOR_MODEL=composer-2 FACTORY_REVIEWER_OPENCODE_MODEL=deepseek/v4
review --focus 'nothing is "lost"; touch INJECTED; $(touch INJECTED)'
eq "automatic: exit 0" "$rc" 0
has "automatic: failure with its reason" "$out" "REVIEWER grok: failed: exit code 1, please log in"
has "automatic: no verdict is a failure" "$out" "REVIEWER antigravity: failed: no verdict"
has "automatic: next tool runs" "$out" "REVIEWER cursor: approve"; has "automatic: another company" "$out" "REVIEWER opencode: approve (model of another company)"; hasnt "automatic: own company only when needed" "$out" "claude"
has "focus: in the prompt" "$(cat "$RD/bundle/prompt.md")" "First priority of this review: nothing is \"lost\""
ok "focus: runs nothing" test ! -e "$RD/bundle/INJECTED"
FACTORY_REVIEWERS=claude review; has "read-only options" "$(cat "$TMP/calls")" "--tools Read,Grep,Glob"
# The model that wrote the code never reviews it.
rm "$TMP/calls"; AUTHOR="grok-4.6"; review; hasnt "author is Grok: not started" "$(cat "$TMP/calls")" "/grok "
rm "$TMP/calls"; AUTHOR="x"; review --author "Claude Sonnet 5"; hasnt "one of two authors: not started" "$(cat "$TMP/calls")" "/claude "
AUTHOR="human"; review; has "author is a person: starts" "$out" "RESULT: approved"
AUTHOR="DeepSeek V4"; FACTORY_REVIEWERS=opencode review; eq "author behind a prefix: exit 3" "$rc" 3; has "  and says why" "$out" "its model wrote the code"
AUTHOR=""; review; eq "no author: refused" "$rc" 1; has "  and says why" "$out" "--author is missing"
AUTHOR="Claude Sonnet 5.6"; FACTORY_REVIEWERS=claude review; eq "chosen reviewer with the author's model: exit 3" "$rc" 3; has "  and says why" "$out" "its model wrote the code"
AUTHOR="Claude Opus 5.6"; FACTORY_REVIEWERS=claude review; eq "other model of the same company: exit 0" "$rc" 0; has "  and says so" "$out" "other model of the same company"
FACTORY_REVIEWERS=y FACTORY_REVIEWER_Y_CMD='echo "VERDICT: approve"' review; eq "model not known: exit 3" "$rc" 3; has "  and says why" "$out" "RESULT: no review by another model"
echo sum > "$TMP/s"; review --post "$TMP/s"; has "model not known: not posted" "$out" "no independent review finished"
FACTORY_REVIEWERS=y FACTORY_REVIEWER_Y_CMD='echo "VERDICT: changes needed"' review; review --post "$TMP/s" --accept x; has "model not known: not posted with a reason" "$out" "no independent review finished"
(cd "$ROOT/skills/03-verify/issue-review/scripts" && python3 -B - <<'PY'
from run_reviewers import company, same_model
for a, b in [("sonnet", "Claude Sonnet 5.6"), ("claude-opus-5-5-low", "Claude Opus 5.6"), ("Claude", "opus"), ("xai/grok-4.7", "Grok"), ("google/gemini-4-neon", "Gemini Neon (High)"), ("gpt-6-codex", "gpt-6"),
             ("claude-opus-5-6[1m]", "openrouter/anthropic/claude-opus-5.6"), ("Claude Opus 5.6 (1M context)", "us.anthropic.claude-opus-5-6-v1:0"),
             ("grok-code-fast", "x-ai/grok-4.7"), ("router/newlab-2", "NewLab 1 beta"),
             ("Amazon Nova Pro", "us.amazon.nova-pro-v1:0"), ("amazon/nova-pro-v1", "Nova Pro"), ("Newlab Swift", "eu.newlab.swift-v2"),
             ("deepseek/v4", "DeepSeek V4"), ("openrouter/deepseek/v4", "DeepSeek V4"), ("mistral/large", "Mistral Large"), ("cohere/r-plus", "Command R Plus"),
             ("mistralai/mixtral-8x7b-instruct", "Mixtral 8x7B"), ("mistralai/pixtral-large-latest", "Pixtral Large"), ("Mistral", "devstral-small"), ("mistral/large", "mistralai/mistral-large-2411"),
             ("nvidia/llama-3.1-nemotron-70b-instruct", "Nvidia Nemotron 70B"), ("open-mixtral-8x7b", "mistralai/mixtral-8x7b-instruct"), ("Nous: Hermes 3 405B Instruct", "nousresearch/hermes-3-llama-3.1-405b"), ("Mistral", "Mixtral 8x7B"), ("Qwen", "QwQ-32B"),
             ("kt/midm-k-3.0-pro", "KT: Mi:dm K 3.0 Pro"), ("tencent/hy4.1-flash:tee", "Tencent: Hy4.1 flash"),
             ("nvidia/newlab/v4", "NewLab V4"), ("google/newlab/pro", "NewLab Pro"), ("microsoft/newlab/mini", "NewLab Mini"), ("microsoft/mai-1", "Microsoft MAI 1"),
             ("deepseek/v4", "deepseek/v4-reasoning"), ("deepseek/v4-0324-fp8", "DeepSeek V4"), ("deepseek/v4 (1M context)", "DeepSeek V4"), ("deepseek/v4:nitro", "DeepSeek V4"),
             ("mistral/large", "mistral/large-it"), ("moonshotai/k2", "moonshotai/k2-vision"), ("deepseek/deepseek-v4-pro", "DeepSeek V4"),
             ("nvidia/newlab-2", "NewLab 2"), ("ollama/newlab-2", "NewLab 2")]:
    assert same_model(a, b) and same_model(b, a), (a, b)
for a, b in [("sonnet", "opus"), ("grok-4.7", "Claude Opus"), ("gemini-4-neon", "gemini-4-carbon"), ("human", "sonnet"), ("deepseek-v4", "qwen3"), ("nova-pro", "nova-lite"), ("newlab-1", "otherlab-1"), ("newlab-pro", "gemini-pro"),
             ("deepseek/v4", "mistral/large"), ("google/claude-opus", "gemini-4-neon"), ("ollama/newlab-2", "llama-4"),
             ("nvidia/newlab-2", "nvidia/nemotron"), ("google/jamba-1.5", "Gemini Neon"), ("nvidia/newlab/v4", "nvidia/nemotron"),
             ("google/newlab/pro", "Gemini Pro"),
             ("Mistral Large", "mistralai/mixtral-8x7b-instruct"), ("Mistral Large", "mistralai/pixtral-large-latest"), ("Mistral Small", "mistralai/magistral-small"),
             ("Mistral Large", "mistralai/mathstral-7b-v0.1"), ("openai/gpt-6:batch", "amazon/ergo-1.0:batch"), ("meta/muse-1.5:tee", "openai/gpt-oss-120b:tee"),
             ("github-copilot/v1", "github-copilot/raptor-mini"), ("opencode/free", "opencode/big-pickle"), ("mistral/large", "arcee-ai/trinity-large"), ("qwen/qwen-2.5-vl-72b-instruct", "baidu/ernie-4.5-vl-424b-a47b"), ("deepseek/deepseek-v4-reasoning", "arcee-ai/maestro-reasoning"), ("Qwen Plus", "Qwen/QwQ-32B"), ("DeepSeek V3", "deepseek-ai/Janus-Pro-7B"), ("x-ai/grok-4.7", "arcee-ai/trinity-large"),
             ("github-copilot/claude-sonnet-4.5", "github-copilot/raptor-mini"), ("opencode/claude-opus-4-6", "opencode/big-pickle"), ("o4-mini", "raptor-mini"), ("microsoft/newlab/mini", "Phi-4"), ("nvidia/newlab-2", "nvidia/jamba-1.5"), ("newlab-pro", "otherlab-pro"), ("amazon/jamba-1.5", "Amazon Nova Pro"), ("gpt-5-mini", "newlab-mini"),
             ("openrouter/openai/gpt-5", "openrouter/newlab/fast-1"), ("Gemini Neon (High)", "acme-high"), ("us.anthropic.claude-opus-5-6-v1:0", "us.newlab.swift-v2")]:
    assert not same_model(a, b) and not same_model(b, a), (a, b)
assert [company(m) for m in ("sonnet", "o3", "grok-4.7", "google/gemini-pro", "newlab-1", "google/claude-opus", "x-ai/grok-4.7", "x-ai/fast-1", "openrouter/deepseek/v4")] \
    == ["anthropic", "openai", "xai", "google", "newlab", "anthropic", "xai", "xai", "deepseek"]
PY
); eq "comparison of model names" "$?" 0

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
export FACTORY_REVIEWER_CLAUDE_MODEL=other; FACTORY_REVIEWERS=claude review; has "model setting" "$(cat "$TMP/calls")" "--model other"; unset FACTORY_REVIEWER_CLAUDE_MODEL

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
echo "looks good" > "$TMP/r1"; review --add helper gpt-6 "$TMP/r1"; eq "--add without a verdict: refused" "$rc" 1
echo "$(eval "$BAD")" > "$TMP/r1"; review --add helper gpt-6 "$TMP/r1"; eq "--add: exit 2" "$rc" 2; has "--add: shown" "$out" "REVIEWER helper: changes needed"
echo "VERDICT: approve" > "$TMP/r2"; review --add helper gpt-6 "$TMP/r2"; eq "--add does not replace a result" "$rc" 1; has "  and says why" "$out" "already has a result"
review --add self "Claude Opus 5" "$TMP/r2"; eq "--add by the author's model: refused" "$rc" 1; has "  and says why" "$out" "wrote the code"
review --post "$TMP/sum.md"; eq "post with changes needed: refused" "$rc" 1; has "  and says why" "$out" "--accept"
review --post "$TMP/sum.md" --accept "ELEVEN is required"; eq "post with a reason: exit 0" "$rc" 0
body="$(cat "$RD/comment.md")"; touch "$TMP/gh/statuses.err"; review --post "$TMP/sum.md" --reject; eq "withdrawal without its status: exit 1" "$rc" 1; has "  and says why" "$out" "GitHub can still allow the merge"; ok "  and is posted" grep -q "result=rejected" "$RD/comment.md"; rm "$TMP/gh/statuses.err" "$RD/withdrawn"
review --post "$TMP/sum.md" --accept "ELEVEN is required"
last_status() { tail -n 1 "$TMP/gh/statuses" 2>/dev/null; }
head_sha="$(git -C "$WT" rev-parse HEAD)"; eq "status: accepted remarks" "$(last_status)" "$head_sha -f state=success -f context=independent-review -f description=Finished, open remarks accepted"
rm "$TMP/gh/statuses"; touch "$TMP/gh/statuses.err"; review --post "$TMP/sum.md" --accept "ELEVEN is required"; eq "status refused: the post is still valid" "$rc" 0; has "  and says so" "$out" "could not set the status independent-review"; rm "$TMP/gh/statuses.err"
has "comment: marker" "$body" "result=accepted -->"; has "comment: reason" "$body" "ELEVEN is required"
has "comment: summary" "$body" "Checked everything."; hasnt "comment: no tool names" "$body" "helper"; has "comment: independence" "$body" "1 of 1 reviews by another model than the one that wrote the code, 1 of them by a model of another company"
echo "Generated with Claude Code" > "$TMP/ad.md"; review --post "$TMP/ad.md" --accept x; eq "AI footer in the summary: refused" "$rc" 1

for a in READ TRIAGE; do access $a; rm -f "$RD/comment.md"; review --post "$TMP/sum.md" --reject; eq "withdraw with $a access: refused" "$rc" 1; has "  and says why" "$out" "cannot write to this repository"; ok "  and nothing is posted" test ! -f "$RD/comment.md"; done
echo '{"viewerPermission":null}' > "$TMP/gh/repo-view.json"; review --post "$TMP/sum.md" --reject; eq "withdraw by an app: refused" "$rc" 1; has "  and says why" "$out" "cannot write to this repository"
rm "$TMP/gh/repo-view.json"; review --post "$TMP/sum.md" --reject; eq "own access not known: refused" "$rc" 1; has "  and says why" "$out" "could not check your access"; ok "  and nothing is posted" test ! -f "$RD/comment.md"
ok "a refused withdrawal leaves no mark" test ! -f "$RD/withdrawn"; ok "a refused withdrawal sets no status" test ! -f "$TMP/gh/statuses"
access ADMIN
review --post "$TMP/ad.md" --reject; eq "withdraw with an invalid summary: refused" "$rc" 1; ok "  and leaves no mark" test ! -f "$RD/withdrawn"
review --post "$TMP/sum.md" --reject; eq "withdraw: exit 0" "$rc" 0; has "status: withdrawal" "$(last_status)" "$head_sha -f state=failure"; has "withdraw: marker" "$(cat "$RD/comment.md")" "commit=$(git -C "$WT" rev-parse HEAD) result=rejected -->"

# Two rounds at once.
FACTORY_REVIEWERS=wait FACTORY_REVIEWER_WAIT_CMD='touch started; sleep 2; echo "VERDICT: approve"' PATH="$NOTOOLS" "$REVIEW" 9 --author "Claude Opus" --repo "$APP" > "$TMP/first" 2>&1 & first=$!
for _ in $(seq 1 50); do [ -f "$RD/bundle/started" ] && break; sleep 0.1; done
for a in "" "--add extra gpt-6 $TMP/r1"; do review $a --reject; eq "--reject without --post ($a): refused" "$rc" 1; has "  and says why" "$out" "--reject requires --post"; done
ok "  and the running round keeps its files" test -f "$RD/bundle/started"
review; eq "second round at once: refused" "$rc" 1; has "  and says why" "$out" "another review of issue 9 is running"
review --post "$TMP/sum.md" --accept x; eq "post during a round: refused" "$rc" 1
wait "$first"; has "first round: finishes" "$(cat "$TMP/first")" "RESULT: approved"; ok "lock is removed" test ! -L "$RD/lock"
ln -s 99999999 "$RD/lock"; review --add extra gpt-6 "$TMP/r1"; eq "lock of a stopped review: ignored" "$rc" 2

# A withdrawal while an approval is being posted, or while a round runs. The fake gh keeps the order.
cp "$TMP/bin/gh" "$TMP/bin/gh-fast"
cat > "$TMP/bin/gh" <<GH
#!/bin/bash
case "\$*" in *"pr comment"*) f="\${@: -1}"; if grep -q 'result=accepted' "\$f"; then touch "$TMP/posting"; sleep 2; fi; grep -o 'result=[a-z]*' "\$f" >> "$TMP/order" ;;
esac
exec "$TMP/bin/gh-fast" "\$@"
GH
chmod +x "$TMP/bin/gh"
FACTORY_REVIEWERS=y FACTORY_REVIEWER_Y_MODEL=other-1 FACTORY_REVIEWER_Y_CMD="$BAD" review
PATH="$NOTOOLS" "$REVIEW" 9 --post "$TMP/sum.md" --accept x --repo "$APP" > "$TMP/first" 2>&1 & first=$!
for _ in $(seq 1 100); do [ -f "$TMP/posting" ] && break; sleep 0.1; done
review --post "$TMP/sum.md" --reject; wait "$first"
eq "withdrawal during a post: comes last" "$(tr '\n' ' ' < "$TMP/order")" "result=accepted result=rejected "; ok "post lock is removed" test ! -L "$RD/post.lock"
# The approval started first, but the withdrawal gets the lock first.
ln -s "$$" "$RD/post.lock"; rm "$TMP/order"
PATH="$NOTOOLS" "$REVIEW" 9 --post "$TMP/sum.md" --accept x --repo "$APP" > "$TMP/first" 2>&1 & first=$!
for _ in $(seq 1 100); do [ -L "$RD/lock" ] && break; sleep 0.1; done
echo "other withdrawal" > "$RD/withdrawn"; rm "$RD/post.lock"; wait "$first"; eq "approval after a withdrawal: refused" "$?" 1; has "  and says why" "$(cat "$TMP/first")" "was withdrawn in the meantime"; ok "  and nothing is posted" test ! -f "$TMP/order"
review --post "$TMP/sum.md" --accept x; eq "new approval later: exit 0" "$rc" 0
ln -s 99999999 "$RD/post.lock"; review --post "$TMP/sum.md" --reject; eq "lock of a stopped post: ignored" "$rc" 0
ln -s "$$" "$RD/lock"; review --post "$TMP/sum.md" --reject; eq "withdrawal during a round: does not wait" "$rc" 0; ok "  and keeps the lock of the round" test -L "$RD/lock"; rm "$RD/lock"
mv "$TMP/bin/gh-fast" "$TMP/bin/gh"

# A round that is stopped ends its reviewers and removes the lock.
rm -f "$RD/bundle/started"
FACTORY_REVIEWERS=wait FACTORY_REVIEWER_WAIT_CMD='echo $$ > pid; sleep 60 & echo $! > child; touch started; wait' PATH="$NOTOOLS" "$REVIEW" 9 --author human --repo "$APP" >/dev/null 2>&1 & first=$!
for _ in $(seq 1 100); do [ -f "$RD/bundle/started" ] && break; sleep 0.1; done
pids="$(cat "$RD/bundle/pid" "$RD/bundle/child")"; kill "$first"; wait "$first"; eq "stopped round: exit 143" "$?" 143
sleep 0.3; for p in $pids; do ok "stopped round: reviewer ended" bash -c "! kill -0 $p 2>/dev/null"; done; ok "stopped round: no lock" test ! -L "$RD/lock"
review --post "$TMP/sum.md" --accept x; eq "stopped round: nothing to post" "$rc" 1
FACTORY_REVIEWERS=wait FACTORY_REVIEWER_WAIT_CMD="$BAD" review; eq "round after a stopped one: works" "$rc" 2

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
eq "post: approved" "$rc" 0; eq "status: approved" "$(last_status)" "$(git -C "$WT" rev-parse HEAD) -f state=success -f context=independent-review -f description=Approved"; has "comment: approved" "$(cat "$RD/comment.md")" "result=approved -->"
echo keep > "$RD/comment.md"; pr; mv "$TMP/gh/pr-comment.json" "$TMP/w"; review --post "$TMP/sum.md"; eq "post fails: exit 1" "$rc" 1; eq "post fails: last comment is kept" "$(cat "$RD/comment.md")" keep; mv "$TMP/w" "$TMP/gh/pr-comment.json"
review --post "$TMP/sum.md" --reject; has "withdraw after an approval: posted" "$out" "REVIEW POSTED"; eq "own comment files are removed" "$(find "$RD" -name 'comment.*.md')" ""
(cd "$WT" && FACTORY_STATE_ROOT=.git/relative-state PATH="$NOTOOLS" "$REVIEW" 9 --post "$TMP/sum.md" --reject >/dev/null 2>&1; FACTORY_STATE_ROOT=.git/relative-state FACTORY_REVIEWERS=claude PATH="$NOTOOLS" "$REVIEW" 9 --author human >/dev/null 2>&1; FACTORY_STATE_ROOT=.git/relative-state PATH="$NOTOOLS" "$REVIEW" 9 --post "$TMP/sum.md" > "$TMP/rel" 2>&1); has "relative state folder: approval after a withdrawal" "$(cat "$TMP/rel")" "REVIEW POSTED"
echo unfinished >> "$WT/list.txt"; commit "$WT" unpushed; echo dirty >> "$WT/list.txt"; pushed="$(git -C "$WT" rev-parse HEAD~1)"; printf '{"headRefOid":"%s"}' "$pushed" > "$TMP/gh/pr-view.json"
review --post "$TMP/sum.md" --reject; has "withdraw during unfinished work: for the PR's commit" "$rc $(cat "$RD/comment.md")" "0 <!-- factory-review commit=$pushed result=rejected"
git -C "$WT" reset -q --hard "$pushed"; eq "withdraw after an approval: exit 0" "$rc" 0; has "withdraw after an approval: marker" "$(cat "$RD/comment.md")" "result=rejected -->"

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

# Withdrawn on another machine, right after this one sets the status.
commit "$WT" again; pr; git -C "$WT" commit -q --allow-empty -m "same code"; pr; gh_permission admin-user admin
FACTORY_REVIEWERS=cursor FACTORY_REVIEWER_CURSOR_MODEL=composer-2 review; new="$(git -C "$WT" rev-parse HEAD)"; same="$(git -C "$WT" rev-parse HEAD~1)"; other="$(git -C "$WT" rev-parse HEAD~2)"
printf 'jq %s "%s" > "%s" && cp "%s" "%s"\n' "'.comments = [{author: {login: \"admin-user\"}, body: \"<!-- factory-review commit=$new result=rejected -->\"}]'" "$TMP/gh/pr-view.json" "$TMP/w3" "$TMP/w3" "$TMP/gh/pr-view.json" > "$TMP/gh/on-status"
rm -f "$TMP/gh/statuses"; review --post "$TMP/sum.md"; eq "withdrawn on another machine: exit 0" "$rc" 0; has "  and says so" "$out" "was withdrawn in the meantime"
has "  and the status is failure" "$(grep "^$new" "$TMP/gh/statuses" | tail -n 1)" "state=failure"
has "  also on the commit before with the same code" "$(cat "$TMP/gh/statuses")" "$same -f state=failure"; hasnt "  but not on other code" "$(cat "$TMP/gh/statuses")" "$other"
pr; echo "touch '$TMP/gh/pr-view.json'; echo '{\"comments\":[{\"author\":{\"login\":\"nobody\"},\"body\":\"<!-- factory-review commit=$new result=rejected -->\"}]}' > '$TMP/gh/pr-view.json'" > "$TMP/gh/on-status"
rm "$TMP/gh/statuses"; review --post "$TMP/sum.md"; has "review cannot be read again: says so" "$out" "could not read the review again"; has "  and the status is failure" "$(grep "^$new" "$TMP/gh/statuses" | tail -n 1)" "state=failure"
rm "$TMP/gh/statuses"; pr; review --post "$TMP/sum.md"; has "posted again: success" "$(last_status)" "$new -f state=success"

# Release a pull request without a review.
cat > "$TMP/gh/pr-view.json" <<'EOF'
{"state":"OPEN","headRefOid":"0123456789012345678901234567890123456789","title":"Fix a typo\u001b[2J","url":"https://github.com/example/repo/pull/7","author":{"login":"someone"},"additions":1,"deletions":1,"changedFiles":1,"files":[{"path":"README.md"}]}
EOF
cat > "$TMP/terminal.py" <<'EOF'
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
os.write(fd, (sys.argv[1] + "\n").encode())
data = b""
while True:
    try:
        part = os.read(fd, 4096)
    except OSError:
        break
    if not part:
        break
    data += part
sys.stdout.write(data.decode(errors="replace"))
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) if hasattr(os, "waitstatus_to_exitcode") else os.waitpid(pid, 0)[1] >> 8)
EOF
release() { rm -f "$TMP/gh/statuses"; out="$(PATH="$NOTOOLS" python3 "$TMP/terminal.py" "$1" "$REVIEW" --release 7 --reason "typo" --repo "$APP" 2>&1)"; rc=$?; }
refused() { eq "release, $1: refused" "$rc" 1; has "  and says why" "$out" "$2"; ok "  and sets no status" test ! -f "$TMP/gh/statuses"; }
release 7; eq "release: exit 0" "$rc" 0; has "release: shows the file" "$out" "README.md"; hasnt "release: no control characters" "$out" "$(printf '\033')"
eq "release: status for the shown commit" "$(last_status)" "0123456789012345678901234567890123456789 -f state=success -f context=independent-review -f description=Released without a review: typo"
release y; refused "other answer" "not released"
access WRITE; release 7; refused "no administrator" "only an administrator"; access ADMIN
rm -f "$TMP/gh/statuses"; out="$(echo 7 | PATH="$NOTOOLS" "$REVIEW" --release 7 --reason typo --repo "$APP" 2>&1)"; rc=$?; refused "without a terminal" "only a person can release"
out="$(PATH="$NOTOOLS" "$REVIEW" --release 7 --repo "$APP" 2>&1)"; rc=$?; refused "without a reason" "requires --reason"
out="$(PATH="$NOTOOLS" "$REVIEW" --release x7 --reason typo --repo "$APP" 2>&1)"; rc=$?; refused "no number" "not a pull request number"
jq '.state = "MERGED"' "$TMP/gh/pr-view.json" > "$TMP/w" && mv "$TMP/w" "$TMP/gh/pr-view.json"; release 7; refused "merged already" "is not open"
finish
