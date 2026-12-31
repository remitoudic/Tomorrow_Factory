#!/usr/bin/env bash
# Squash-merge the PR of <issue-id> when every gate passes, then watch deployment.
#
#   ship_pr.sh <issue-id> [--dry-run] [--repo <path>]
#
# Exit codes:
#   0  merged + deployed (or dry-run: all gates pass)
#   1  gate failed, nothing merged
#   4  merged, deployment failed
#   5  merged, deployment result unknown
# Compatible with macOS bash 3.2.
set -uo pipefail

# An exported CDPATH would send cd to another folder.
unset CDPATH
SHIP_DIR="$(cd "$(dirname "$0")" && pwd)"
SK=""
for candidate in \
  "$SHIP_DIR/../../issue-solving/scripts" \
  "$SHIP_DIR/../../../04-ship/issue-solving/scripts"; do
  if [ -f "$candidate/wt_lib.sh" ]; then
    SK="$candidate"
    break
  fi
done
[ -n "$SK" ] || { printf 'ERROR: issue-solving scripts not found next to issue-shipping\n' >&2; exit 1; }
# shellcheck disable=SC1090
. "$SK/wt_lib.sh"

ID="" DRY=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --repo) shift; REPO_ARG="${1:-}"; [ -n "$REPO_ARG" ] || die "--repo requires a path" ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) [ -z "$ID" ] || die "only one issue at a time"; ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: ship_pr.sh <issue-id> [--dry-run] [--repo <path>]"
check_id "$ID"

wt_init "$REPO_ARG"

DEF_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
DEPLOY_WF="${FACTORY_DEPLOY_WORKFLOW:-deploy.yml}"

[ -d "$MAIN" ] || die "repo directory not found: $MAIN"
cd "$MAIN" || exit 1

FAILED=0
ok()   { say "  ok    $*"; }
gate() { say "  FAIL  $1: $2"; FAILED=1; }

git fetch -q origin || die "git fetch failed; cannot compare with ${DEF_BRANCH}"
BR="$(find_branch "$MAIN" "$ID")"
[ -n "$BR" ] || die "no branch found for issue $ID in $MAIN"

PR="$(gh pr list --head "$BR" --state open --json number -q '.[0].number')" || die "gh pr list failed"
if [ -z "$PR" ]; then
  DONE="$(gh pr list --head "$BR" --state merged --json url -q '.[0].url')"
  [ -n "$DONE" ] && die "nothing to do, PR is already merged: $DONE"
  die "no open PR for $BR"
fi
case "$PR" in *[!0-9]*) die "invalid PR number '$PR' for $BR" ;; esac
field() { gh pr view "$PR" --json "$1" -q ".$1"; }

URL="$(field url)"
HEAD_SHA="$(field headRefOid)"
[ -n "$URL" ] && [ -n "$HEAD_SHA" ] || die "could not read PR #$PR"
say "Gates for $URL ($BR @ $(printf '%.8s' "$HEAD_SHA"))"

# 1. Deliverables exist. The scripts called here use the exported FACTORY_MAIN_REPO.
STATE="$("$SK/wt_state.sh" "$ID" 2>&1)"
NEXT="$(printf '%s\n' "$STATE" | sed -n 's/^NEXT=//p' | tail -n 1)"
if [ "$NEXT" = "done" ]; then ok "spec, report, and issue comment exist"; else gate STATE "wt_state.sh says NEXT=${NEXT:-?}"; fi

# 2. PR state
[ "$(field state)" = OPEN ] || gate PR "not open"
[ "$(field isDraft)" = false ] || gate PR "is a draft"
[ "$(field baseRefName)" = "$DEF_BRANCH" ] || gate PR "base is not $DEF_BRANCH"
if [ "$(field reviewDecision)" = CHANGES_REQUESTED ]; then gate REVIEW "changes requested"; else ok "no changes requested"; fi
# The review must cover the code of the PR head, see review.sh of /issue-review.
case "$(review_status "$MAIN" "$PR" "$HEAD_SHA" "$ID")" in
  approved) ok "independent review approved" ;;
  accepted) ok "independent review finished, open remarks accepted on the PR" ;;
  rejected)
    gate REVIEW "the independent review asks for changes"
    [ "$DRY" = 1 ] || publish_review "$MAIN" "$PR" "$HEAD_SHA" "$ID" || true ;;
  outdated) gate REVIEW "the code changed after the independent review; run: factory review $ID" ;;
  missing) gate REVIEW "no independent review on the PR (only results of people with write access count); run: factory review $ID" ;;
  *) gate REVIEW "could not read the independent review" ;;
esac

# 3. Worktree matches PR head & branch is up to date
WT="$(awk -v b="refs/heads/$BR" '/^worktree /{w=substr($0,10)} /^branch /{if($2==b){print w;exit}}' <<< "$(git worktree list --porcelain)")"
if [ -z "$WT" ]; then
  gate WORKTREE "no worktree has $BR checked out"
else
  [ -z "$(git -C "$WT" status --porcelain)" ] || gate WORKTREE "uncommitted or untracked files in $WT"
  if [ "$(git -C "$WT" rev-parse HEAD)" = "$HEAD_SHA" ]; then ok "worktree matches PR head"; else gate WORKTREE "local HEAD differs from PR"; fi
fi
BEHIND="$(git rev-list --count "${HEAD_SHA}..origin/${DEF_BRANCH}" 2>/dev/null || echo '?')"
if [ "$BEHIND" = 0 ]; then ok "contains latest $DEF_BRANCH"; else gate BEHIND "${DEF_BRANCH} has ${BEHIND} newer commit(s); rebase and retest"; fi

# 4. Manual verification report passed
REP=""
NUM="$(issue_num "$ID")"
for k in "$ID" "$NUM"; do
  for fname in "report.md" "bericht.md"; do
    [ -n "$REP" ] || REP="$(git show "${HEAD_SHA}:docs/testing/issue_${k}_manual_checks/${fname}" 2>/dev/null || true)"
  done
done
if [ -z "$REP" ]; then
  gate REPORT "verification report is not in the PR"
else
  # The same check as post_report.sh.
  case "$(printf '%s\n' "$REP" | /usr/bin/python3 -I "$SK/post_report_lib.py" verdict -)" in
    passed) ok "manual checks passed" ;;
    failed) gate REPORT "a manual check failed" ;;
    unclear) gate REPORT "a result starts with neither Passed nor Failed" ;;
    *) gate REPORT "no passed check found" ;;
  esac
fi

# 5. Preflight
if PRE="$("$SK/wt_preflight.sh" "$ID" --pr "$PR" 2>&1)" && grep -q 'PREFLIGHT OK' <<< "$PRE"; then
  ok "preflight"
else
  gate PREFLIGHT "see details below"
  printf '%s\n' "$PRE" | tail -n 8 | sed 's/^/        /'
fi

# 6. CI checks & mergeability
# optional: true for a workflow in FACTORY_OPTIONAL_WORKFLOWS (a jq function).
export FACTORY_OPTIONAL_WORKFLOWS="${FACTORY_OPTIONAL_WORKFLOWS:-}"
OPTIONAL='def optional: . as $name | $name != "" and (env.FACTORY_OPTIONAL_WORKFLOWS | split(",") | map(gsub("^\\s+|\\s+$"; "")) | any(. == $name));'
# Reads the checks and the workflow runs of the PR head, then sets CI_MSG and CI:
# green, bad (unfinished or failed), or none (no usable result yet).
read_ci() {
  local checks runs total actions passed bad names later run_bad run_names run_later
  CI=none
  # Only GitHub Actions checks have a workflowName. Deployment previews and other
  # commit statuses must be green too, but they do not count as CI.
  # Of an optional workflow, only a real failure counts. The REVIEW gate checks the review itself.
  checks="$(gh pr view "$PR" --json statusCheckRollup -q "$OPTIONAL"' [.statusCheckRollup[]? | select((.context // "") != "independent-review") | {o: ((.workflowName // "") | optional), w: (.workflowName // ""), a: ((.workflowName // "") != ""), n: ((.name // .context // "?") | gsub("\\s+"; " ")), r: (if (.conclusion // "") != "" then .conclusion else (.state // "PENDING") end)}] | [.[] | select(.r | IN("SUCCESS", "NEUTRAL", "SKIPPED") | not)] as $open | [$open[] | select(.o and (.r | IN("CANCELLED", "PENDING")))] as $later | ($open - $later) as $bad | map(select(.o | not)) as $ci | "\(length) \([$ci[] | select(.a)] | length) \([$ci[] | select(.a and .r == "SUCCESS")] | length) \($bad | length) \([$bad[].n] | join(", "))\n\([$later[].n] | join(", "))\n\([$later[] | select(.r == "CANCELLED") | .w] | unique | join(","))"' 2>/dev/null)"
  { read -r total actions passed bad names; read -r later; read -r CANCELLED_WORKFLOWS; } <<EOF
$checks
EOF
  export CANCELLED_WORKFLOWS
  # A workflow can be queued, or fail to start, without any visible check. Every
  # unfinished run blocks. Of the finished runs of a workflow and event, the newest
  # one counts, but a skipped run never replaces an older result. A run whose job never got
  # a machine is a failure here, so a failed optional run is only ignored when its check says
  # that it was cancelled. The second line names the optional runs that are not waited for.
  runs="$(gh run list --commit "$HEAD_SHA" --limit 100 --json databaseId,workflowDatabaseId,workflowName,event,status,conclusion -q "$OPTIONAL"' [group_by([.workflowDatabaseId, .event])[] | (map(select(.status == "completed" and .conclusion != "skipped")) | max_by(.databaseId)) as $last | .[] | select(.status != "completed" or (.databaseId == $last.databaseId and (.conclusion | IN("success", "neutral") | not))) | (.workflowName // "?") as $w | {w: $w, later: (($w | optional) and (.status != "completed" or .conclusion == "cancelled" or (.conclusion == "failure" and (env.CANCELLED_WORKFLOWS | split(",") | any(. == $w)))))}] | (map(select(.later | not).w)) as $bad | "\($bad | length) \($bad | join(", "))\n\(map(select(.later).w) | unique | join(", "))"' 2>/dev/null)"
  { read -r run_bad run_names; read -r run_later; } <<EOF
$runs
EOF
  case "${total:-x}${actions:-x}${passed:-x}${bad:-x}" in *[!0-9]*) CI_MSG="could not read checks"; return ;; esac
  case "${run_bad:-x}" in *[!0-9]*) CI_MSG="could not read workflow runs"; return ;; esac
  if [ "$bad" -gt 0 ]; then CI=bad; CI_MSG="not green: $names"
  elif [ "$run_bad" -gt 0 ]; then CI=bad; CI_MSG="workflow not finished or failed: $run_names"
  elif [ "$actions" = 0 ]; then CI_MSG="no CI checks ran on this PR; create a CI workflow for pull requests first, then let it pass"
  elif [ "$passed" = 0 ]; then CI_MSG="all $actions CI check(s) were skipped"
  else later="${later:-$run_later}"; CI=green; CI_MSG="CI checks green ($passed passed${later:+; not waited for: $later})"; fi
}
# Checks register one by one after a push, so watch for the whole waiting time and
# stop early only for an unfinished or failed check.
CI_WAIT="${FACTORY_CI_WAIT_SECONDS:-30}"
case "$CI_WAIT" in ''|*[!0-9]*) die "FACTORY_CI_WAIT_SECONDS must be a number of seconds, not '$CI_WAIT'" ;; esac
CI_DEADLINE=$((SECONDS + 10#$CI_WAIT))
while :; do
  read_ci
  [ "$CI" != bad ] && [ "$SECONDS" -lt "$CI_DEADLINE" ] || break
  sleep 3
done
if [ "$CI" = green ]; then ok "$CI_MSG"; else gate CHECKS "$CI_MSG"; fi

M="UNKNOWN"
for _ in 1 2 3 4 5 6; do
  M="$(field mergeable)"
  [ "$M" = UNKNOWN ] || break
  sleep 3
done
if [ "$M" = MERGEABLE ]; then ok "no merge conflicts"; else gate MERGEABLE "GitHub says ${M:-?}"; fi

# 7. Concurrent deployment guard
DEPLOYS=0
git cat-file -e "origin/${DEF_BRANCH}:.github/workflows/${DEPLOY_WF}" 2>/dev/null && DEPLOYS=1
if [ "$DEPLOYS" = 1 ]; then
  if RUNNING="$(gh run list --workflow "$DEPLOY_WF" --limit 10 --json status,url -q '[.[]|select(.status!="completed")|.url]|join(" ")')"; then
    if [ -z "$RUNNING" ]; then ok "no deployment running"; else gate DEPLOY_RUNNING "$RUNNING"; fi
  else
    gate DEPLOY_RUNNING "could not query deployment runs"
  fi
fi

if [ "$FAILED" = 1 ]; then say "NOT MERGED"; exit 1; fi
if [ "$DRY" = 1 ]; then say "ALL GATES PASS (dry run, nothing merged)"; exit 0; fi

# A check may have started or failed while the other gates ran.
read_ci
[ "$CI" = green ] || { gate CHECKS "$CI_MSG"; say "NOT MERGED"; exit 1; }
# A rule of the repository can require the status of the review. GitHub may need a moment to see it.
TRIES=1
if publish_review "$MAIN" "$PR" "$HEAD_SHA" "$ID"; then TRIES=3; fi
while :; do
  # The review may have been withdrawn.
  case "$(review_status "$MAIN" "$PR" "$HEAD_SHA" "$ID")" in
    approved|accepted) ;;
    *) gate REVIEW "the independent review changed while the gates ran"; publish_review "$MAIN" "$PR" "$HEAD_SHA" "$ID" || true
      say "NOT MERGED"; exit 1 ;;
  esac
  gh pr merge "$PR" --squash --match-head-commit "$HEAD_SHA"
  RC=$?
  TRIES=$((TRIES - 1))
  [ "$RC" != 0 ] && [ "$TRIES" -gt 0 ] && [ "$(field state)" != MERGED ] || break
  sleep 3
  read_ci
  [ "$CI" = green ] || { gate CHECKS "$CI_MSG"; say "NOT MERGED"; exit 1; }
done
[ "$(field state)" = MERGED ] || { say "NOT MERGED (gh exit $RC)"; exit 1; }
SHA="$(gh pr view "$PR" --json mergeCommit -q .mergeCommit.oid)"
say "MERGED $URL as $SHA"
[ "$DEPLOYS" = 1 ] || { say "no deploy workflow (${DEPLOY_WF}) in this repo"; exit 0; }

RUN=""
for _ in $(seq 1 24); do
  RUN="$(gh run list --workflow "$DEPLOY_WF" --commit "$SHA" --limit 1 --json databaseId -q '.[0].databaseId // empty' 2>/dev/null)"
  [ -n "$RUN" ] && break
  sleep 5
done
[ -n "$RUN" ] || { say "DEPLOY UNKNOWN: no run found for $SHA"; exit 5; }
say "Deployment: $(gh run view "$RUN" --json url -q .url)"

for _ in $(seq 1 120); do
  R="$(gh run view "$RUN" --json status,conclusion -q '.status+" "+(.conclusion // "")' 2>/dev/null)"
  case "$R" in
    "completed success") say "DEPLOY OK"; exit 0 ;;
    completed*) say "DEPLOY FAILED (${R#completed })"; exit 4 ;;
  esac
  sleep 15
done
say "DEPLOY UNKNOWN: still running after 30 minutes"; exit 5
