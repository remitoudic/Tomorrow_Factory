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

# 1. Deliverables exist
STATE="$("$SK/wt_state.sh" "$ID" --repo "$MAIN" 2>&1)"
NEXT="$(printf '%s\n' "$STATE" | sed -n 's/^NEXT=//p' | tail -n 1)"
if [ "$NEXT" = "done" ]; then ok "spec, report, and issue comment exist"; else gate STATE "wt_state.sh says NEXT=${NEXT:-?}"; fi

# 2. PR state
[ "$(field state)" = OPEN ] || gate PR "not open"
[ "$(field isDraft)" = false ] || gate PR "is a draft"
[ "$(field baseRefName)" = "$DEF_BRANCH" ] || gate PR "base is not $DEF_BRANCH"
if [ "$(field reviewDecision)" = CHANGES_REQUESTED ]; then gate REVIEW "changes requested"; else ok "no changes requested"; fi

# 3. Worktree matches PR head & branch is up to date
WT="$(git worktree list --porcelain | awk -v b="refs/heads/$BR" '/^worktree /{w=substr($0,10)} /^branch /{if($2==b){print w;exit}}')"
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
if PRE="$("$SK/wt_preflight.sh" "$ID" --pr "$PR" --repo "$MAIN" 2>&1)" && printf '%s\n' "$PRE" | grep -q 'PREFLIGHT OK'; then
  ok "preflight"
else
  gate PREFLIGHT "see details below"
  printf '%s\n' "$PRE" | tail -n 8 | sed 's/^/        /'
fi

# 6. CI checks & mergeability
# Prints "<number of checks> <number of successful checks> <names of checks that are not green>".
read_checks() {
  gh pr view "$PR" --json statusCheckRollup -q '[.statusCheckRollup[]? | {n: (.name // .context), r: (if (.conclusion // "") != "" then .conclusion else (.state // "PENDING") end)}] | "\(length) \([.[] | select(.r == "SUCCESS")] | length) \([.[] | select(.r | IN("SUCCESS", "NEUTRAL", "SKIPPED") | not) | .n] | join(", "))"' 2>/dev/null
}
# GitHub needs a moment to register checks after a push.
CI_WAIT="${FACTORY_CI_WAIT_SECONDS:-30}"
while :; do
  read -r TOTAL PASSED BAD <<EOF
$(read_checks)
EOF
  [ "${TOTAL:-}" = 0 ] && [ "$CI_WAIT" -gt 0 ] || break
  sleep 3; CI_WAIT=$((CI_WAIT - 3))
done
if [ -z "${TOTAL:-}" ]; then gate CHECKS "could not read checks"
elif [ "$TOTAL" = 0 ]; then gate CHECKS "no CI checks ran on this PR; create a CI workflow for pull requests first, then let it pass"
elif [ -n "$BAD" ]; then gate CHECKS "not green: $BAD"
elif [ "$PASSED" = 0 ]; then gate CHECKS "all $TOTAL CI check(s) were skipped"
else ok "CI checks green ($PASSED passed)"; fi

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

gh pr merge "$PR" --squash --match-head-commit "$HEAD_SHA"
RC=$?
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
