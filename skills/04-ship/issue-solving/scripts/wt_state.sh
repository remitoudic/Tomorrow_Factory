#!/usr/bin/env bash
# Report how far an /issue-solving run for <issue-id> already got, so resumed
# runs pick up at the first missing deliverable.
#
#   wt_state.sh <issue-id> [--repo <path>]
#
# Last line: NEXT=<phase1|phase2-implement|phase2-pr|phase2-review|phase3|phase3-push|phase3-post|done>
set -uo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo)
      shift
      [ $# -gt 0 ] || die "--repo requires a directory path"
      REPO_ARG="$1"
      ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_state.sh <issue-id> [--repo <path>]"
check_id "$ID"
wt_init "$REPO_ARG"

NUM="$(issue_num "$ID")"
[ -d "$MAIN" ] || die "repo directory not found: $MAIN"
if git -C "$MAIN" remote get-url origin >/dev/null 2>&1; then
  git -C "$MAIN" fetch -q origin 2>/dev/null || true
fi

WT="$(wt_dir "$ID")"
BR="$(find_branch "$MAIN" "$ID")"
if [ ! -d "$WT" ] && [ -n "$BR" ]; then
  WT_FOUND="$(git -C "$MAIN" worktree list --porcelain 2>/dev/null | awk -v b="refs/heads/$BR" '
    /^worktree / { wt=substr($0, 10) }
    /^branch /   { if ($2 == b) { print wt; exit } }
  ')"
  [ -n "$WT_FOUND" ] && WT="$WT_FOUND"
fi

cd "$MAIN" || exit 1

ISSUE_TITLE="" ISSUE_STATE="" COMMENTS_TEXT=""
if command -v gh >/dev/null 2>&1 && git -C "$MAIN" remote get-url origin >/dev/null 2>&1; then
  ISSUE_TITLE="$(gh issue view "$NUM" --json title,state -q '.title + "  [" + .state + "]"' 2>/dev/null || true)"
  ISSUE_STATE="$(gh issue view "$NUM" --json state -q '.state' 2>/dev/null || true)"
  COMMENTS_TEXT="$(gh issue view "$NUM" --json comments -q '.comments[].body' 2>/dev/null || true)"
fi

say "repo:      $MAIN"
say "issue:     #$NUM ${ISSUE_TITLE}"
say "worktree:  $([ -d "$WT" ] && echo "$WT" || echo 'missing')"
say "branch:    ${BR:-missing}"

SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
BASE_REF="origin/${FACTORY_DEFAULT_BRANCH}"
git rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1 || BASE_REF="${FACTORY_DEFAULT_BRANCH}"

SPEC="" AHEAD=0 DIRTY=0 HAS_CODE=0 E2E_SPEC="" ACTIVE_PR="" PRSTATE="" PRDISPLAY="" REPORT=0 REPORT_LOCAL=0 COMMENT=0 REVIEW=""
if [ -n "$BR" ]; then
  REF="$BR"
  git rev-parse -q --verify "$BR" >/dev/null 2>&1 || REF="origin/$BR"
  SPEC="$(git ls-tree -r --name-only "$REF" "$SPEC_DIR" 2>/dev/null | grep -E "^${SPEC_DIR}/(${ID}|${NUM})-" | head -n 1 || true)"
  AHEAD="$(git rev-list --count "${BASE_REF}..${REF}" 2>/dev/null || echo 0)"
  if [ -n "$(git diff --name-only "${BASE_REF}...${REF}" -- ":!${SPEC_DIR}/*" 2>/dev/null || true)" ]; then
    HAS_CODE=1
  fi
  E2E_SPEC="$(git ls-tree -r --name-only "$REF" tests/e2e 2>/dev/null | grep -E "^tests/e2e/(mobile/)?issue_(${ID}|${NUM})_.*\.spec\.(ts|js)$" | head -n 1 || true)"
  for rdir in "docs/testing/issue_${ID}_manual_checks" "docs/testing/issue_${NUM}_manual_checks"; do
    REPORT_FILES="$(git ls-tree -r --name-only "origin/$BR" "$rdir" 2>/dev/null || true)"
    if grep -qE '(report|bericht)\.md$' <<< "$REPORT_FILES" && grep -q '\.pdf$' <<< "$REPORT_FILES"; then
      REPORT=1
      break
    fi
    LOCAL_REPORT="$(git ls-tree -r --name-only "$REF" "$rdir" 2>/dev/null || true)"
    if grep -qE '(report|bericht)\.md$' <<< "$LOCAL_REPORT" && grep -q '\.pdf$' <<< "$LOCAL_REPORT"; then
      REPORT_LOCAL=1
    fi
  done
  if command -v gh >/dev/null 2>&1 && git -C "$MAIN" remote get-url origin >/dev/null 2>&1; then
    PR_JSON="$(gh pr list --head "$BR" --state all --json number,state,url 2>/dev/null || echo '[]')"
    read -r ACTIVE_PR PRSTATE PRDISPLAY <<EOF
$(/usr/bin/python3 - "$PR_JSON" <<'PY'
import json, sys
prs = json.loads(sys.argv[1] or "[]")
open_prs = [p for p in prs if p.get("state") == "OPEN"]
merged_prs = [p for p in prs if p.get("state") == "MERGED"]
closed_prs = [p for p in prs if p.get("state") == "CLOSED"]
if open_prs:
    p = open_prs[0]
    print(f"{p['number']} OPEN #{p['number']}_OPEN")
elif merged_prs:
    p = merged_prs[0]
    print(f"{p['number']} MERGED #{p['number']}_MERGED")
elif closed_prs:
    p = closed_prs[0]
    print(f" - CLOSED #{p['number']}_CLOSED_(inactive)")
else:
    print(" - NONE none")
PY
)
EOF
    [ "${ACTIVE_PR:-}" = "-" ] && ACTIVE_PR=""
    PRDISPLAY="${PRDISPLAY//_/ }"
    if [ "${PRSTATE:-}" = "OPEN" ] && [ -n "$ACTIVE_PR" ]; then
      MERGEABLE="$(gh pr view "$ACTIVE_PR" --json mergeable -q .mergeable 2>/dev/null || true)"
      [ -n "$MERGEABLE" ] && PRDISPLAY="$PRDISPLAY [$MERGEABLE]"
      REVIEW="$(review_status "$MAIN" "$ACTIVE_PR" "$REF" "$ID")"
    fi
  fi
fi

if [ -d "$WT" ]; then
  [ -n "$(git -C "$WT" status --porcelain --untracked-files=no 2>/dev/null)" ] && DIRTY=1
  if [ "$HAS_CODE" = 0 ] && [ -n "$(git -C "$WT" status --porcelain -- ":!${SPEC_DIR}/*" 2>/dev/null)" ]; then
    HAS_CODE=1
  fi
  if [ -z "$E2E_SPEC" ]; then
    for f in "$WT"/tests/e2e/issue_"${ID}"_*.spec.* "$WT"/tests/e2e/issue_"${NUM}"_*.spec.* "$WT"/tests/e2e/mobile/issue_"${NUM}"_*.spec.*; do
      [ -f "$f" ] && { E2E_SPEC="${f#$WT/} (uncommitted)"; break; }
    done
  fi
  if [ -z "$SPEC" ]; then
    for f in "$WT/$SPEC_DIR/${ID}-"*.md "$WT/$SPEC_DIR/${NUM}-"*.md; do
      [ -f "$f" ] && { SPEC="${f#$WT/} (uncommitted)"; break; }
    done
  fi
fi

# No pipe into grep -q: it stops at the first match, and pipefail then reports the broken pipe.
if grep -Eq "Manual Verification for Issue #(${ID}|${NUM})\b|issue_(${ID}|${NUM})_manual_checks" <<< "$COMMENTS_TEXT"; then
  COMMENT=1
fi

say "spec:      ${SPEC:-missing}"
say "commits:   $AHEAD ahead of $BASE_REF$([ "$DIRTY" = 1 ] && echo ', uncommitted changes in worktree')"
say "e2e:       ${E2E_SPEC:-missing}"
say "PR:        ${PRDISPLAY:-none}"
[ -z "$REVIEW" ] || say "review:    $REVIEW"
if [ "$REPORT" = 1 ]; then
  say "report:    committed (report.md + pdf on origin)"
elif [ "$REPORT_LOCAL" = 1 ]; then
  say "report:    committed locally (not pushed to origin)"
else
  say "report:    missing"
fi
say "comment:   $([ "$COMMENT" = 1 ] && echo posted || echo missing)"

if [ -z "$SPEC" ]; then NEXT=phase1
elif [ -z "$ACTIVE_PR" ]; then
  if [ "$HAS_CODE" = 0 ]; then NEXT=phase2-implement; else NEXT=phase2-pr; fi
elif [ -n "$REVIEW" ] && [ "$REVIEW" != approved ] && [ "$REVIEW" != accepted ]; then NEXT=phase2-review
elif [ "$REPORT" = 0 ]; then
  if [ "$REPORT_LOCAL" = 1 ]; then NEXT=phase3-push; else NEXT=phase3; fi
elif [ "$COMMENT" = 0 ]; then NEXT=phase3-post
else NEXT="done"
fi

if [ "$ISSUE_STATE" = "CLOSED" ]; then
  say "note:      GitHub issue #$NUM is CLOSED — confirm before continuing"
fi
say "NEXT=$NEXT"
