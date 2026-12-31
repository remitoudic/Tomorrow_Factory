#!/usr/bin/env bash
# Post <outDir>/report.md on the GitHub issue with the referenced PNGs attached.
# Bash on purpose: builds --attach flags with a bash array.
#
#   post_report.sh <issue-id> <outDir> [--update | --force-new]
#                  [--max-desktop-width 420] [--max-mobile-width 390]
#
# Checks before posting: report exists, is committed and pushed, does not link
# the default branch, every result is Passed, and every image exists.
set -euo pipefail
# An exported CDPATH would send cd to another folder.
unset CDPATH
HERE="$(cd "$(dirname "$0")" && pwd)"
LIB="$HERE/post_report_lib.py"
DEF_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"

ID="" OUT="" MODE="" MAX_DESKTOP=420 MAX_MOBILE=390
while [ $# -gt 0 ]; do
  case "$1" in
    --update) MODE=update ;;
    --force-new) MODE=force-new ;;
    --max-desktop-width) shift; MAX_DESKTOP="${1:?missing width}" ;;
    --max-mobile-width) shift; MAX_MOBILE="${1:?missing width}" ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    -*) echo "unknown flag: $1" >&2; exit 1 ;;
    *)
      if [ -z "$ID" ]; then ID="$1"
      elif [ -z "$OUT" ]; then OUT="$1"
      else echo "unexpected argument: $1" >&2; exit 1
      fi
      ;;
  esac
  shift
done
[ -n "$ID" ] && [ -n "$OUT" ] || { echo "usage: post_report.sh <issue-id> <outDir> [--update|--force-new]" >&2; exit 1; }
NUM="$(printf '%s' "$ID" | sed -nE 's/^([0-9]+).*/\1/p')"
[ -n "$NUM" ] || { echo "invalid issue id: $ID" >&2; exit 1; }

OUT="${OUT%/}"
if [ "${POST_REPORT_SKIP_GIT:-0}" != 1 ]; then
  REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "$REPO_ROOT" ]; then
    case "$OUT" in
      "$REPO_ROOT"/*) OUT="${OUT#"$REPO_ROOT"/}" ;;
    esac
    cd "$REPO_ROOT"
  fi
fi

B="$OUT/report.md"
[ -f "$B" ] || { [ -f "$OUT/bericht.md" ] && B="$OUT/bericht.md"; }
[ -f "$B" ] || { echo "missing $OUT/report.md" >&2; exit 1; }

case "$(/usr/bin/python3 -I "$LIB" verdict "$B")" in
  passed) ;;
  failed) echo "report has a failed step: do not post (Phase 3 failure path)" >&2; exit 1 ;;
  unclear) echo "report has a result that starts with neither Passed nor Failed: do not post" >&2; exit 1 ;;
  *) echo "report has no result: do not post" >&2; exit 1 ;;
esac
if grep -Eq "github\.com/[^ )]*/(blob|raw)/${DEF_BRANCH}/" "$B"; then
  echo "report links ${DEF_BRANCH}: use the feature branch" >&2
  exit 1
fi

if [ "${POST_REPORT_SKIP_GIT:-0}" != 1 ]; then
  BRANCH="$(git branch --show-current)"
  [ -n "$BRANCH" ] || { echo "detached HEAD: check out the feature branch" >&2; exit 1; }
  git fetch -q origin "$BRANCH"
  if [ -n "$(git status --porcelain -- "$OUT")" ] || [ -n "$(git diff "origin/$BRANCH" --name-only -- "$OUT")" ]; then
    echo "report in $OUT is not committed and pushed to origin/$BRANCH yet" >&2
    exit 1
  fi
fi

REFS_FILE="$(mktemp)"
COMMENTS_FILE="$(mktemp)"
BODY_FILE="$(mktemp)"
trap 'rm -f "$REFS_FILE" "$COMMENTS_FILE" "$BODY_FILE"' EXIT
/usr/bin/python3 -I "$LIB" refs "$B" "$OUT" >"$REFS_FILE"

args=()
while IFS= read -r ref; do
  [ -n "$ref" ] && args+=(--attach "$ref")
done <"$REFS_FILE"
[ "${#args[@]}" -gt 0 ] || { echo "no screenshots to attach" >&2; exit 1; }

if [ "${POST_REPORT_DRY_RUN:-0}" = 1 ]; then
  echo "DRY RUN: would post on #$NUM with $(( ${#args[@]} / 2 )) attachment(s):"
  cat "$REFS_FILE"
  exit 0
fi

REPO="${GH_REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
gh api --paginate "repos/$REPO/issues/$NUM/comments?per_page=100" --jq '.[]' \
  | /usr/bin/python3 -I -c 'import json,sys; print(json.dumps([json.loads(l) for l in sys.stdin if l.strip()]))' >"$COMMENTS_FILE"

ACTION=new
if EXISTING="$(/usr/bin/python3 -I "$LIB" existing "$NUM" "$COMMENTS_FILE" "$ID")"; then
  EXISTING_ID="${EXISTING%% *}"
  EXISTING_URL="$(printf '%s' "$EXISTING" | awk '{print $2}')"
  case "$MODE" in
    "")
      echo "a verification comment already exists on #$NUM: $EXISTING_URL" >&2
      echo "pass --update (edit it) or --force-new (post another one)" >&2
      exit 1
      ;;
    update)
      ME="$(gh api user --jq .login)"
      if [ "$(/usr/bin/python3 -I "$LIB" can-edit "$ME" "$EXISTING_ID" "$COMMENTS_FILE")" != yes ]; then
        echo "cannot --update: $EXISTING_URL is not your latest comment on #$NUM; use --force-new" >&2
        exit 1
      fi
      ACTION=edit
      ;;
  esac
fi

if [ "$ACTION" = edit ]; then
  URL="$(gh issue comment "$NUM" -R "$REPO" --edit-last --body-file "$B" "${args[@]}")"
else
  URL="$(gh issue comment "$NUM" -R "$REPO" --body-file "$B" "${args[@]}")"
fi
echo "$URL"
if [ "${POST_REPORT_SKIP_GIT:-0}" != 1 ]; then
  # The report is a new commit, so the result of the independent review is set on it again.
  (
    # shellcheck disable=SC1091
    . "$HERE/wt_lib.sh"
    wt_init ""
    PR="$(gh pr list --head "$BRANCH" --state open --json number -q '.[0].number // empty' 2>/dev/null)"
    [ -z "$PR" ] || publish_review "$MAIN" "$PR" "$(git rev-parse "origin/$BRANCH")" "$ID"
  ) || true
fi

CID="${URL##*issuecomment-}"
case "$CID" in ''|*[!0-9]*) CID="${EXISTING_ID:-}" ;; esac
[ -n "$CID" ] || { echo "WARN: could not determine comment id from '$URL'; widths not normalized" >&2; exit 0; }
gh api "repos/$REPO/issues/comments/$CID" --jq .body >"$BODY_FILE"
if /usr/bin/python3 -I "$LIB" normalize "$BODY_FILE" "$B" "$MAX_DESKTOP" "$MAX_MOBILE"; then
  gh api -X PATCH "repos/$REPO/issues/comments/$CID" -F body=@"$BODY_FILE" >/dev/null \
    && echo "normalized screenshot widths in comment $CID"
fi
