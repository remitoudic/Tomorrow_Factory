#!/usr/bin/env bash
# Independent review of the change of <issue-id> by other AI tools.
#
#   review.sh <issue-id> [--focus <text>]       start a review round and print the reviews
#   review.sh <issue-id> --add <name> <file>    add a review that was written without this script
#   review.sh <issue-id> --post <summary-file> [--accept <reason> | --reject]
#                                               post the result on the pull request
#   review.sh --list                            show the reviewers on this machine
#   All of them take --repo <path>.
#
# Exit codes: 0 all approve, 1 error, 2 a reviewer asks for changes, 3 no reviewer finished
# Compatible with macOS bash 3.2.
set -euo pipefail

unset CDPATH
REVIEW_DIR="$(cd "$(dirname "$0")" && pwd)"
SK=""
for candidate in \
  "$REVIEW_DIR/../../issue-solving/scripts" \
  "$REVIEW_DIR/../../../04-ship/issue-solving/scripts"; do
  if [ -f "$candidate/wt_lib.sh" ]; then
    SK="$candidate"
    break
  fi
done
[ -n "$SK" ] || { printf 'ERROR: issue-solving scripts not found next to issue-review\n' >&2; exit 1; }
# shellcheck disable=SC1090
. "$SK/wt_lib.sh"

ID="" ACTION=run FOCUS="" NAME="" FILE="" ACCEPT="" REJECT=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --focus) shift; FOCUS="${1:?--focus requires a text}" ;;
    --add) ACTION=add; NAME="${2:?--add requires a name and a file}"; FILE="${3:?--add requires a name and a file}"; shift 2 ;;
    --post) ACTION=post; shift; FILE="${1:?--post requires a summary file}" ;;
    --accept) shift; ACCEPT="${1:?--accept requires a reason}" ;;
    --reject) REJECT=1 ;;
    --list) ACTION=list ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) [ -z "$ID" ] || die "only one issue at a time"; ID="$1" ;;
  esac
  shift
done
if [ "$ACTION" != list ]; then
  [ -n "$ID" ] || die "usage: review.sh <issue-id> [--focus <text>] [--repo <path>]"
  check_id "$ID"
fi
if [ -n "$FILE" ]; then
  [ -s "$FILE" ] || die "file is missing or empty: $FILE"
  FILE="$(cd "$(dirname "$FILE")" && pwd)/$(basename "$FILE")"
fi

wt_init "$REPO_ARG"
if [ "$ACTION" = list ]; then exec python3 "$REVIEW_DIR/run_reviewers.py" list; fi
cd "$MAIN"
if git remote get-url origin >/dev/null 2>&1; then
  git fetch -q origin 2>/dev/null || warn "git fetch failed; using the last known $FACTORY_DEFAULT_BRANCH"
fi

# The change: the committed state of the issue's branch.
BR="$(find_branch "$MAIN" "$ID")"
[ -n "$BR" ] || die "no branch found for issue $ID in $MAIN"
REF="refs/heads/$BR"
git rev-parse -q --verify "$REF" >/dev/null || REF="refs/remotes/origin/$BR"
HEAD_SHA="$(git rev-parse "$REF^{commit}")"
WT="$(git worktree list --porcelain | awk -v b="refs/heads/$BR" '/^worktree /{w=substr($0,10)} /^branch /{if($2==b){print w;exit}}')"
if [ -n "$WT" ] && [ -n "$(git -C "$WT" status --porcelain -- . ":(exclude)docs/testing/issue_${ID}_manual_checks")" ]; then
  die "uncommitted or untracked files in $WT; commit them first, because reviewers only see commits"
fi
RD="$(state_dir "$ID")/review"
BUNDLE="$RD/bundle"
REVIEWS="$RD/reviews"

# Two rounds at once would mix their results.
mkdir -p "$RD"
if ! mkdir "$RD/lock" 2>/dev/null; then
  owner="$(cat "$RD/lock/pid" 2>/dev/null || true)"
  if [ -z "$owner" ] || kill -0 "$owner" 2>/dev/null; then
    die "another review of issue $ID is running (process ${owner:-unknown}); wait for it. If none is running, delete $RD/lock"
  fi
  warn "removing the lock of a review that was stopped"
  rm -rf "$RD/lock"
  mkdir "$RD/lock" 2>/dev/null || die "another review of issue $ID just started"
fi
trap 'rm -rf "$RD/lock"' EXIT
echo $$ > "$RD/lock/pid"

# The reviews in $REVIEWS are for the commit in $RD/commit.
require_current() {
  [ -f "$RD/commit" ] || die "no review round yet; run: factory review $ID"
  review_covers "$MAIN" "$(cat "$RD/commit")" "$HEAD_SHA" "$ID" || die "the code changed after the review; run: factory review $ID"
}

# summary: print the result of each reviewer and return the exit code of the script.
summary() {
  python3 "$REVIEW_DIR/run_reviewers.py" summary "$REVIEWS"
}

prepare_bundle() {
  local spec base
  base="$(git merge-base "$(review_base "$MAIN")" "$HEAD_SHA")" || die "$BR and $FACTORY_DEFAULT_BRANCH have no common commit"
  # Reviewers of a later round check the findings of the earlier one.
  if ls "$REVIEWS"/*.md >/dev/null 2>&1; then
    cat "$REVIEWS"/*.md > "$RD/previous.md"
  fi
  rm -rf "$BUNDLE" "$REVIEWS" "$RD/commit"
  mkdir -p "$BUNDLE/repo" "$REVIEWS"
  # Not git archive: it leaves out files that .gitattributes marks as export-ignore.
  GIT_INDEX_FILE="$RD/index" git read-tree "$HEAD_SHA"
  GIT_INDEX_FILE="$RD/index" git checkout-index -a -f --prefix="$BUNDLE/repo/"
  rm -f "$RD/index"
  review_diff "$MAIN" "$base" "$HEAD_SHA" "$ID" > "$BUNDLE/change.diff"
  [ -s "$BUNDLE/change.diff" ] || die "$BR has no changes to review"
  spec="$(git ls-tree -r --name-only "$HEAD_SHA" -- "$FACTORY_SPEC_DIR" | grep -E "^${FACTORY_SPEC_DIR}/(${ID}|$(issue_num "$ID"))-[^/]+\.md$" | head -n 1 || true)"
  if [ -n "$spec" ]; then
    git show "$HEAD_SHA:$spec" > "$BUNDLE/issue.md"
  elif ! gh issue view "$(issue_num "$ID")" --json title,body -q '"# " + .title + "\n\n" + .body' > "$BUNDLE/issue.md" 2>/dev/null; then
    echo "No description found. Judge the change by its own purpose." > "$BUNDLE/issue.md"
    warn "no spec and no GitHub issue found for $ID"
  fi
  [ ! -f "$RD/previous.md" ] || cp "$RD/previous.md" "$BUNDLE/previous.md"
  {
    cat "$REVIEW_DIR/../references/reviewer_prompt.md"
    [ ! -f "$BUNDLE/previous.md" ] || printf '\nThis is a later round. previous.md has the reviews of the round before. First check whether each of their findings is fixed, then look for new defects that the fixes cause.\n'
    [ -z "$FOCUS" ] || printf '\nFirst priority of this review: %s\n' "$FOCUS"
  } > "$BUNDLE/prompt.md"
  printf '%s\n' "$HEAD_SHA" > "$RD/commit"
}

case "$ACTION" in
  run)
    prepare_bundle
    say "Reviewing $BR @ $(printf '%.8s' "$HEAD_SHA") in $BUNDLE"
    python3 "$REVIEW_DIR/run_reviewers.py" run "$BUNDLE" "$REVIEWS"
    rc=0; summary || rc=$?
    if [ "$rc" = 3 ]; then
      say "Let a fresh agent without your history follow $BUNDLE/prompt.md in that folder, save its answer to a file, and run:"
      say "  factory review $ID --add <name> <file>"
    fi
    exit "$rc"
    ;;
  add)
    require_current
    python3 "$REVIEW_DIR/run_reviewers.py" add "$REVIEWS" "$NAME" "$FILE"
    summary
    ;;
  post)
    require_current
    rc=0; summary || rc=$?
    case "$rc" in
      0) RESULT=approved ;;
      2) if [ "$REJECT" = 1 ]; then RESULT=rejected
         elif [ -n "$ACCEPT" ]; then RESULT=accepted
         else die "a reviewer asks for changes; fix them and review again, or give the reason with --accept"; fi ;;
      *) die "no reviewer finished, so there is no result to post" ;;
    esac
    PR="$(gh pr list --head "$BR" --state open --json number -q '.[0].number')" || die "gh pr list failed"
    [ -n "$PR" ] || die "no open PR for $BR"
    [ "$(gh pr view "$PR" --json headRefOid -q .headRefOid)" = "$HEAD_SHA" ] || die "PR #$PR has another commit than $BR; push first"
    {
      printf '<!-- factory-review commit=%s result=%s -->\n## Independent Review\n\n' "$HEAD_SHA" "$RESULT"
      python3 "$REVIEW_DIR/run_reviewers.py" headline "$REVIEWS"
      [ "$RESULT" != rejected ] || printf '\n**Changes needed.** This replaces an earlier approval of the same code.\n'
      [ "$RESULT" != accepted ] || printf '\n**Accepted with open remarks:** %s\n' "$ACCEPT"
      printf '\n'
      cat "$FILE"
    } > "$RD/comment.md"
    /usr/bin/env python3 -I "$SK/text_hygiene.py" "the summary" < "$RD/comment.md" || die "fix the summary and post again"
    gh pr comment "$PR" --body-file "$RD/comment.md"
    say "REVIEW POSTED on PR #$PR ($RESULT)"
    ;;
esac
