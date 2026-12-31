#!/usr/bin/env bash
# Independent review of the change of <issue-id> by other AI tools.
#
#   review.sh <issue-id> --author <model> [--focus <text>]
#                                               start a review round and print the reviews. The author
#                                               is the AI model that wrote the code, or "human"
#   review.sh <issue-id> --add <name> <model> <file>
#                                               add a review that was written without this script
#   review.sh <issue-id> --post <summary-file> [--accept <reason> | --reject]
#                                               post the result on the pull request
#   review.sh --release <pr> --reason <text>    let the owner merge a small pull request without a
#                                               review. Only for a person, in a terminal
#   review.sh --list                            show the reviewers on this machine
#   All of them take --repo <path>.
#
# Exit codes: 0 all approve, 1 error, 2 a reviewer asks for changes, 3 no independent review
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

ID="" ACTION=run FOCUS="" NAME="" FILE="" ACCEPT="" REJECT=0 AUTHOR="" MODEL="" REPO_ARG="" REASON=""
while [ $# -gt 0 ]; do
  case "$1" in
    --focus) shift; FOCUS="${1:?--focus requires a text}" ;;
    --author) shift; AUTHOR="${AUTHOR}${AUTHOR:+,}${1:?--author requires a model}" ;;
    --add)
      [ $# -ge 4 ] || die "--add requires a name, a model, and a file"
      ACTION=add; NAME="$2"; MODEL="$3"; FILE="$4"; shift 3 ;;
    --post) ACTION=post; shift; FILE="${1:?--post requires a summary file}" ;;
    --accept) shift; ACCEPT="${1:?--accept requires a reason}" ;;
    --reject) REJECT=1 ;;
    --release) ACTION=release; shift; PR="${1:?--release requires a pull request number}" ;;
    --reason) shift; REASON="${1:?--reason requires a text}" ;;
    --list) ACTION=list ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) [ -z "$ID" ] || die "only one issue at a time"; ID="$1" ;;
  esac
  shift
done
if [ "$ACTION" = release ]; then
  [ -z "$ID" ] || die "--release takes a pull request, not an issue"
  case "$PR" in *[!0-9]*) die "not a pull request number: $PR" ;; esac
  case "$REASON" in *[A-Za-z]*) ;; *) die "--release requires --reason <text>" ;; esac
elif [ "$ACTION" != list ]; then
  [ -n "$ID" ] || die "usage: review.sh <issue-id> [--focus <text>] [--repo <path>]"
  check_id "$ID"
fi
if [ "$ACTION" = run ]; then
  case "$AUTHOR" in *[A-Za-z]*) ;; *) die "--author is missing: name the AI model that wrote the code, for example --author \"Claude Opus 5\", or \"human\"" ;; esac
fi
[ "$REJECT" = 0 ] || [ "$ACTION" = post ] || die "--reject requires --post <summary-file>"
[ "$REJECT" = 0 ] || [ -z "$ACCEPT" ] || die "--accept and --reject cannot be combined"
if [ -n "$FILE" ]; then
  [ -s "$FILE" ] || die "file is missing or empty: $FILE"
  FILE="$(cd "$(dirname "$FILE")" && pwd)/$(basename "$FILE")"
fi

wt_init "$REPO_ARG"
if [ "$ACTION" = list ]; then exec python3 "$REVIEW_DIR/run_reviewers.py" list; fi
cd "$MAIN"
# The gate only counts results of people who can write to the repository. can_write does not
# work here: GitHub only answers it for people who can write. For an app the value is empty.
own_access() {
  ACCESS="$(gh repo view --json viewerPermission -q '.viewerPermission // "NONE"' 2>/dev/null)" \
    || die "could not check your access to this repository, so nothing was posted; check 'gh auth status' and try again"
}
if [ "$ACTION" = release ]; then
  # Agents use the account of the owner, so the command also needs a person at a terminal.
  [ -t 0 ] && [ -t 1 ] || die "only a person can release a pull request, in a terminal; an agent must not do it"
  own_access
  [ "$ACCESS" = ADMIN ] || die "only an administrator of the repository can release a pull request"
  # One request, so that the released commit is the one that is shown.
  INFO="$(gh pr view "$PR" --json state,headRefOid,title,url,author,additions,deletions,changedFiles,files -q '[.state, .headRefOid, "\(.title)", "\(.url)", "By \(.author.login), \(.changedFiles) file(s), +\(.additions) -\(.deletions)", (.files[]? | "  \(.path)")] | map(gsub("[[:cntrl:]]"; "?")) | .[]')" \
    || die "could not read PR #$PR"
  { read -r STATE; read -r HEAD_SHA; } <<< "$INFO"
  [ "$STATE" = OPEN ] || die "PR #$PR is not open"
  say "$(sed 1,2d <<< "$INFO")"
  say "Commit $(printf '%.8s' "$HEAD_SHA") can then be merged without an independent review. Look at the change first."
  printf 'Type the number of the pull request to release it: '
  read -r ANSWER || ANSWER=""
  [ "$ANSWER" = "$PR" ] || die "not released"
  set_review_status "$MAIN" "$HEAD_SHA" success "Released without a review: $REASON" || die "not released"
  say "RELEASED PR #$PR. A new commit needs a new release."
  exit 0
fi
RD="$(state_dir "$ID")/review"
# A withdrawal that starts after this point stops this post.
WITHDRAWN="$(cat "$RD/withdrawn" 2>/dev/null || true)"
if git remote get-url origin >/dev/null 2>&1; then
  git fetch -q origin 2>/dev/null || warn "git fetch failed; using the last known $FACTORY_DEFAULT_BRANCH"
fi

# The change: the committed state of the issue's branch.
BR="$(find_branch "$MAIN" "$ID")"
[ -n "$BR" ] || die "no branch found for issue $ID in $MAIN"
REF="refs/heads/$BR"
git rev-parse -q --verify "$REF" >/dev/null || REF="refs/remotes/origin/$BR"
HEAD_SHA="$(git rev-parse "$REF^{commit}")"
WT="$(awk -v b="refs/heads/$BR" '/^worktree /{w=substr($0,10)} /^branch /{if($2==b){print w;exit}}' <<< "$(git worktree list --porcelain)")"
if [ "$REJECT" = 0 ] && [ -n "$WT" ] && [ -n "$(git -C "$WT" status --porcelain -- . ":(exclude)docs/testing/issue_${ID}_manual_checks")" ]; then
  die "uncommitted or untracked files in $WT; commit them first, because reviewers only see commits"
fi
BUNDLE="$RD/bundle"
REVIEWS="$RD/reviews"

# take_lock <path>: false when a running process has it. The lock is a link that names its
# process, so that it is created in one step.
take_lock() {
  local owner
  owner="$(readlink "$1" || true)"
  if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null && mkdir "$1.old" 2>/dev/null; then
    # Only one process at a time gets here, and it checks again.
    [ "$(readlink "$1" || true)" != "$owner" ] || rm -f "$1"
    rmdir "$1.old"
  fi
  ln -s "$$" "$1" 2>/dev/null
}

RUNNER=""
cleanup() {
  local lock
  if [ -n "$RUNNER" ] && kill "$RUNNER" 2>/dev/null; then wait "$RUNNER" || true; fi
  for lock in "$RD/lock" "$RD/post.lock"; do
    [ "$(readlink "$lock" || true)" != "$$" ] || rm -f "$lock"
  done
}
mkdir -p "$RD"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
# Two rounds at once would mix their results. A withdrawal does not wait for a round.
if [ "$REJECT" = 0 ]; then
  take_lock "$RD/lock" \
    || die "another review of issue $ID is running (process $(readlink "$RD/lock" || true)); wait for it. If none is running, delete $RD/lock and $RD/lock.old"
fi
# One post at a time, so that the comments arrive in the right order.
if [ "$ACTION" = post ]; then
  own_access
  case "$ACCESS" in
    ADMIN|MAINTAIN|WRITE) ;;
    *) die "your GitHub account cannot write to this repository, so the result would not count; nothing was posted" ;;
  esac
  tries=0
  until take_lock "$RD/post.lock"; do
    tries=$((tries + 1))
    [ "$tries" -lt 120 ] || die "another post for issue $ID is running (process $(readlink "$RD/post.lock" || true)); try again. If none is running, delete $RD/post.lock and $RD/post.lock.old"
    sleep 0.5
  done
  if [ "$REJECT" = 0 ] && [ "$(cat "$RD/withdrawn" 2>/dev/null || true)" != "$WITHDRAWN" ]; then
    die "the approval was withdrawn in the meantime; run: factory review $ID"
  fi
fi

# The reviews in $REVIEWS are for the commit in $RD/commit.
require_current() {
  [ -f "$RD/commit" ] || die "no review round yet; run: factory review $ID"
  FACTORY_REVIEW_AUTHOR="$(cat "$RD/author")"
  export FACTORY_REVIEW_AUTHOR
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
  printf '%s\n' "$AUTHOR" > "$RD/author"
  export FACTORY_REVIEW_AUTHOR="$AUTHOR"
  printf '%s\n' "$HEAD_SHA" > "$RD/commit"
}

case "$ACTION" in
  run)
    prepare_bundle
    say "Reviewing $BR @ $(printf '%.8s' "$HEAD_SHA") in $BUNDLE"
    # In the background, so that this script can stop it at any time.
    python3 "$REVIEW_DIR/run_reviewers.py" run "$BUNDLE" "$REVIEWS" &
    RUNNER=$!
    rc=0; wait "$RUNNER" || rc=$?
    RUNNER=""
    [ "$rc" = 0 ] || exit 1
    rc=0; summary || rc=$?
    if [ "$rc" = 3 ]; then
      say "Let a fresh agent with another model and without your history follow $BUNDLE/prompt.md in that folder, save its answer to a file, and run:"
      say "  factory review $ID --add <name> <model> <file>"
    fi
    exit "$rc"
    ;;
  add)
    require_current
    python3 "$REVIEW_DIR/run_reviewers.py" add "$REVIEWS" "$NAME" "$MODEL" "$FILE"
    summary
    ;;
  post)
    # A withdrawal needs no review round: it only makes the gate stricter.
    rc=0
    if [ "$REJECT" = 1 ]; then rc=rejected; else require_current; summary || rc=$?; fi
    case "$rc" in
      rejected) RESULT=rejected ;;
      0) RESULT=approved ;;
      2) if [ -n "$ACCEPT" ]; then RESULT=accepted
         else die "a reviewer asks for changes; fix them and review again, or give the reason with --accept"; fi ;;
      *) die "no independent review finished, so there is no result to post" ;;
    esac
    PR="$(gh pr list --head "$BR" --state open --json number -q '.[0].number')" || die "gh pr list failed"
    [ -n "$PR" ] || die "no open PR for $BR"
    PR_SHA="$(gh pr view "$PR" --json headRefOid -q .headRefOid)" || die "could not read PR #$PR"
    # Local work, such as a fix that is not finished, must not stop a withdrawal.
    [ "$REJECT" = 0 ] || HEAD_SHA="$PR_SHA"
    [ "$PR_SHA" = "$HEAD_SHA" ] || die "PR #$PR has another commit than $BR; push first"
    # A withdrawal can run at the same time as another post, so each one has its own file.
    COMMENT="$RD/comment.$$.md"
    {
      printf '<!-- factory-review commit=%s result=%s -->\n## Independent Review\n\n' "$HEAD_SHA" "$RESULT"
      [ "$RESULT" = rejected ] || python3 "$REVIEW_DIR/run_reviewers.py" headline "$REVIEWS"
      [ "$RESULT" != rejected ] || printf '\n**Changes needed.** This replaces an earlier approval of the same code.\n'
      [ "$RESULT" != accepted ] || printf '\n**Accepted with open remarks:** %s\n' "$ACCEPT"
      printf '\n'
      cat "$FILE"
    } > "$COMMENT"
    /usr/bin/env python3 -I "$SK/text_hygiene.py" "the summary" < "$COMMENT" || { rm -f "$COMMENT"; die "fix the summary and post again"; }
    [ "$REJECT" = 0 ] || printf '%s %s\n' "$$" "$(date +%s)" > "$RD/withdrawn"
    gh pr comment "$PR" --body-file "$COMMENT" || { rm -f "$COMMENT"; die "could not post the review on PR #$PR"; }
    mv -f "$COMMENT" "$RD/comment.md"
    say "REVIEW POSTED on PR #$PR ($RESULT)"
    case "$RESULT" in
      rejected) ;;
      *)
        if [ "$RESULT" = approved ]; then TEXT="Approved"; else TEXT="Finished, open remarks accepted"; fi
        set_review_status "$MAIN" "$HEAD_SHA" success "$TEXT" || exit 0
        # Someone can have withdrawn it on another machine in the meantime. "missing" only means that
        # GitHub does not show the new comment yet.
        case "$(review_status "$MAIN" "$PR" "$HEAD_SHA" "$ID")" in
          rejected) warn "the review was withdrawn in the meantime" ;;
          unknown) warn "could not read the review again, so its status is set to failure; post it again" ;;
          *) exit 0 ;;
        esac ;;
    esac
    withdraw_status "$MAIN" "$HEAD_SHA" "$ID" \
      || die "the review is withdrawn on PR #$PR, but its status on GitHub is not. If a rule requires the status, GitHub can still allow the merge. Run the command again with --reject"
    ;;
esac
