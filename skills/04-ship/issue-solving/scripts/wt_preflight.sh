#!/usr/bin/env bash
# Pre-commit / pre-PR hygiene check for an issue worktree.
#
#   wt_preflight.sh <issue-id> [--fix] [--pr <pr-number>] [--cwd] [--no-e2e] [--repo <path>]
#
# Checks:
#   1. Other-issue docs/testing/ diffs (auto-restored with --fix; fails if committed).
#   2. Scratch artifacts in docs/testing/ (pages.json, cases.json, failure.*, *.png.txt).
#   3. Feature spec presence in ${FACTORY_SPEC_DIR}/<id>-*.md.
#   4. Mandatory E2E spec presence (unless --no-e2e or spec marks Not applicable:).
#   5. Mermaid GitHub-safe syntax check in the feature spec.
#   6. report.md / bericht.md hygiene (no default-branch links, no missing images).
#   7. Commit hygiene on origin/${FACTORY_DEFAULT_BRANCH}..HEAD (no AI trailers, no auto-close).
#   8. PR title/body hygiene when --pr <number> is passed.
set -uo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" FIX=0 PR_NUM="" USE_CWD=0 NO_E2E=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --fix) FIX=1 ;;
    --cwd) USE_CWD=1 ;;
    --no-e2e) NO_E2E=1 ;;
    --pr) shift; PR_NUM="${1:-}"; [ -n "$PR_NUM" ] || die "--pr requires a PR number" ;;
    --repo) shift; REPO_ARG="${1:-}"; [ -n "$REPO_ARG" ] || die "--repo requires a path" ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_preflight.sh <issue-id> [--fix] [--pr <pr-number>] [--cwd] [--no-e2e]"

if [ -n "$REPO_ARG" ]; then
  load_env "$REPO_ARG"
  MAIN="$FACTORY_MAIN_REPO"
  case "$FACTORY_WORKTREE_ROOT" in
    /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
    *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
  esac
fi

NUM="$(issue_num "$ID")"
SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
DEF_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"

WT=""
if [ "$USE_CWD" = 1 ]; then
  WT="$(pwd)"
elif [ -d "$(wt_dir "$ID")" ]; then
  WT="$(wt_dir "$ID")"
else
  br="$(find_branch "$MAIN" "$ID")"
  if [ -n "$br" ]; then
    WT="$(git -C "$MAIN" worktree list --porcelain 2>/dev/null | awk -v b="refs/heads/$br" '
      /^worktree / { wt=substr($0, 10) }
      /^branch /   { if ($2 == b) { print wt; exit } }
    ')"
  fi
fi
[ -n "$WT" ] && [ -d "$WT" ] || die "worktree not found for $ID (tried $(wt_dir "$ID"))"

BASE_REF="origin/${DEF_BRANCH}"
git -C "$WT" rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1 || BASE_REF="$DEF_BRANCH"

if [ "$FIX" = 1 ]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in
      *"issue_${ID}_"*|*"issue_${NUM}_"*) continue ;;
    esac
    git -C "$WT" reset -q HEAD -- "$f" 2>/dev/null || true
    say "unstaged other-issue docs/testing file: $f"
  done <<EOF
$(git -C "$WT" -c core.quotePath=false diff --cached --name-only -- docs/testing 2>/dev/null || true)
EOF
  restore_other_testing_files "$WT" "$ID"
fi

FAIL=0
fail_msg() { printf 'FAIL: %s\n' "$*" >&2; FAIL=1; }

# 1. Other-issue docs/testing/ pollution
other_testing=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "$f" in *"issue_${ID}_"*|*"issue_${NUM}_"*) continue ;; esac
  other_testing="${other_testing}${other_testing:+$'\n'}  $f (unstaged)"
done <<EOF
$(git -C "$WT" -c core.quotePath=false diff --name-only -- docs/testing 2>/dev/null || true)
EOF
while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "$f" in *"issue_${ID}_"*|*"issue_${NUM}_"*) continue ;; esac
  other_testing="${other_testing}${other_testing:+$'\n'}  $f (staged)"
done <<EOF
$(git -C "$WT" -c core.quotePath=false diff --cached --name-only -- docs/testing 2>/dev/null || true)
EOF
[ -n "$other_testing" ] && fail_msg "docs/testing/ has uncommitted diffs for other issues (run with --fix):"$'\n'"$other_testing"

if git -C "$WT" rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1; then
  committed_other=""
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in *"issue_${ID}_"*|*"issue_${NUM}_"*) continue ;; esac
    committed_other="${committed_other}${committed_other:+$'\n'}  $f"
  done <<EOF
$(git -C "$WT" -c core.quotePath=false diff --name-only --diff-filter=AM "${BASE_REF}...HEAD" -- docs/testing 2>/dev/null || true)
EOF
  [ -n "$committed_other" ] && fail_msg "docs/testing/ has committed files for other issues:"$'\n'"$committed_other"
fi

# 2. Scratch artifacts in docs/testing/
scratch_hits=""
while IFS= read -r line; do
  [ -n "$line" ] || continue
  st="${line:0:2}"
  case "$st" in *D*) continue ;; esac
  path="${line:3}"
  case "$path" in *" -> "*) path="${path##* -> }" ;; esac
  base="$(basename "$path")"
  case "$base" in
    pages.json|cases.json|failure.png|failure.txt|*.png.txt)
      scratch_hits="${scratch_hits}${scratch_hits:+$'\n'}  $path"
      ;;
  esac
done <<EOF
$(git -C "$WT" -c core.quotePath=false status --porcelain -- docs/testing 2>/dev/null || true)
EOF
[ -n "$scratch_hits" ] && fail_msg "scratch artifacts found in docs/testing/ (move to \$WT_LOG_DIR or remove):"$'\n'"$scratch_hits"

# 3. Feature spec presence
spec_found=0
spec_path=""
if git -C "$WT" rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1; then
  spec_rel="$(git -C "$WT" diff --name-only --diff-filter=AM "${BASE_REF}...HEAD" -- "$SPEC_DIR" 2>/dev/null | grep -E "^${SPEC_DIR}/(${ID}|${NUM})-[^/]+\.md$" | head -n 1 || true)"
  if [ -n "$spec_rel" ]; then
    spec_found=1
    [ -f "$WT/$spec_rel" ] && spec_path="$WT/$spec_rel"
  fi
fi
if [ "$spec_found" = 0 ] && [ -d "$WT/$SPEC_DIR" ]; then
  for cand in "$WT/$SPEC_DIR/${ID}-"*.md "$WT/$SPEC_DIR/${NUM}-"*.md; do
    if [ -f "$cand" ]; then
      spec_found=1
      spec_path="$cand"
      break
    fi
  done
fi
[ "$spec_found" = 1 ] || fail_msg "no feature spec found matching ${SPEC_DIR}/${ID}-*.md in branch diff or worktree"

# 4. Mandatory E2E spec check
e2e_found=0
if git -C "$WT" rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1; then
  if git -C "$WT" diff --name-only --diff-filter=AM "${BASE_REF}...HEAD" -- tests/e2e 2>/dev/null | grep -qE "^tests/e2e/(mobile/)?issue_(${ID}|${NUM})_.*\.spec\.(ts|js)$"; then
    e2e_found=1
  fi
fi
if [ "$e2e_found" = 0 ] && [ -d "$WT/tests/e2e" ]; then
  for cand in "$WT"/tests/e2e/issue_"${ID}"_*.spec.* "$WT"/tests/e2e/issue_"${NUM}"_*.spec.* "$WT"/tests/e2e/mobile/issue_"${ID}"_*.spec.* "$WT"/tests/e2e/mobile/issue_"${NUM}"_*.spec.*; do
    [ -f "$cand" ] && { e2e_found=1; break; }
  done
fi
if [ "$e2e_found" = 0 ] && [ "$NO_E2E" = 0 ]; then
  e2e_na=0
  if [ -n "$spec_path" ] && [ -f "$spec_path" ]; then
    if /usr/bin/python3 - "$spec_path" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"^#{2,4}\s+End-to-end tests\b(.*?)(?=^#{1,4}\s|\Z)", text, re.M | re.S | re.I)
if m and re.search(r"\bNot applicable:", m.group(1), re.I):
    sys.exit(0)
sys.exit(1)
PY
    then
      e2e_na=1
    fi
  fi
  [ "$e2e_na" = 1 ] || fail_msg "missing mandatory E2E spec tests/e2e/issue_${ID}_*.spec.* (or mark #### End-to-end tests 'Not applicable:' / pass --no-e2e)"
fi

# 5. Mermaid GitHub-safe syntax check
if [ -n "$spec_path" ] && [ -f "$spec_path" ]; then
  if ! /usr/bin/python3 - "$spec_path" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
blocks = re.findall(r"```mermaid\s*\n(.*?)```", text, re.S | re.I)
if not blocks:
    sys.exit(0)
html_re = re.compile(r"</?(?:select|input|button|div|span|p|br|a|img|table|tr|td|th|ul|ol|li|b|i|em|strong|code|pre|form|label|textarea|option|h[1-6])\b[^>]*>", re.I)
link_label_re = re.compile(r"\|([^|\n]+)\|")
bad = False
for b_idx, block in enumerate(blocks, start=1):
    for l_idx, line in enumerate(block.splitlines(), start=1):
        for m in link_label_re.finditer(line):
            lbl = m.group(1)
            if any(ch in lbl for ch in "{}[]"):
                print(f"FAIL: {sys.argv[1]} mermaid block {b_idx} line {l_idx}: link label |{lbl}| contains {{}} or []", file=sys.stderr)
                bad = True
        hm = html_re.search(line)
        if hm:
            print(f"FAIL: {sys.argv[1]} mermaid block {b_idx} line {l_idx}: raw HTML tag {hm.group(0)}", file=sys.stderr)
            bad = True
sys.exit(1 if bad else 0)
PY
  then
    FAIL=1
  fi
fi

# 6. report.md / bericht.md hygiene
for rdir in "docs/testing/issue_${ID}_manual_checks" "docs/testing/issue_${NUM}_manual_checks"; do
  for fname in "report.md" "bericht.md"; do
    bfile="$WT/$rdir/$fname"
    [ -f "$bfile" ] || continue
    if grep -Eq "github\.com/[^ )]*/(blob|raw)/${DEF_BRANCH}/" "$bfile"; then
      fail_msg "$rdir/$fname links to ${DEF_BRANCH} instead of the feature branch"
    fi
    if ! /usr/bin/python3 - "$WT" "$bfile" <<'PY'
import os, re, sys
wt, bfile = sys.argv[1], sys.argv[2]
text = open(bfile, encoding="utf-8").read()
pat = re.compile(r'!\[[^\]]*\]\(([^)]+\.png)\)|<img\b[^>]*\bsrc=["\']([^"\']+\.png)["\']', re.I)
bad = False
for m in pat.finditer(text):
    ref = (m.group(1) or m.group(2)).strip()
    if not os.path.isfile(os.path.join(wt, ref)):
        print(f"FAIL: {bfile} references missing image: {ref}", file=sys.stderr)
        bad = True
sys.exit(1 if bad else 0)
PY
    then
      FAIL=1
    fi
  done
  [ "$ID" = "$NUM" ] && break
done

# 7. Commit hygiene
if git -C "$WT" rev-parse -q --verify "$BASE_REF" >/dev/null 2>&1; then
  commits="$(git -C "$WT" rev-list "${BASE_REF}..HEAD" 2>/dev/null || true)"
  if [ -n "$commits" ]; then
    if ! /usr/bin/python3 - "$WT" "$commits" <<'PY'
import re, subprocess, sys
wt = sys.argv[1]
commits = [c for c in sys.argv[2].splitlines() if c.strip()]
ai_re = re.compile(r"(?im)(?:^\s*(?:Co-authored-by|Signed-off-by)\s*:.*\b(?:Cursor|cursoragent|Claude|Gemini|Antigravity|Copilot|Anthropic|OpenAI)\b|\b(?:Generated\s+(?:by|with)\s+(?:Cursor|Claude|Gemini|AI)|Made\s+with\s+Cursor)\b)")
close_re = re.compile(r"(?i)\b(?:Closes?|Closed|Fix(?:es|ed)?|Resolves?|Resolved)\s+#[0-9]+")
bad = False
for sha in commits:
    msg = subprocess.check_output(["git", "-C", wt, "log", "-1", "--format=%B", sha], text=True)
    m1 = ai_re.search(msg)
    if m1:
        print(f"FAIL: commit {sha[:8]} contains AI attribution: {m1.group(0).strip()}", file=sys.stderr)
        bad = True
    m2 = close_re.search(msg)
    if m2:
        print(f"FAIL: commit {sha[:8]} contains auto-closing keyword: {m2.group(0).strip()}", file=sys.stderr)
        bad = True
sys.exit(1 if bad else 0)
PY
    then
      FAIL=1
    fi
  fi
fi

# 8. PR title/body hygiene
if [ -n "$PR_NUM" ]; then
  pr_json="$(cd "$WT" && gh pr view "$PR_NUM" --json title,body 2>/dev/null || true)"
  if [ -z "$pr_json" ]; then
    fail_msg "could not read PR #$PR_NUM via gh pr view"
  else
    if ! /usr/bin/python3 - "$PR_NUM" "$pr_json" <<'PY'
import json, re, sys
pr_num = sys.argv[1]
data = json.loads(sys.argv[2])
text = (data.get("title") or "") + "\n" + (data.get("body") or "")
ai_re = re.compile(r"(?im)(?:^\s*(?:Co-authored-by|Signed-off-by)\s*:.*\b(?:Cursor|cursoragent|Claude|Gemini|Antigravity|Copilot|Anthropic|OpenAI)\b|\b(?:Generated\s+(?:by|with)\s+(?:Cursor|Claude|Gemini|AI)|Made\s+with\s+Cursor)\b)")
close_re = re.compile(r"(?i)\b(?:Closes?|Closed|Fix(?:es|ed)?|Resolves?|Resolved)\s+#[0-9]+")
bad = False
for m in ai_re.finditer(text):
    print(f"FAIL: PR #{pr_num} contains AI attribution: {m.group(0).strip()}", file=sys.stderr)
    bad = True
for m in close_re.finditer(text):
    print(f"FAIL: PR #{pr_num} contains auto-closing keyword: {m.group(0).strip()}", file=sys.stderr)
    bad = True
sys.exit(1 if bad else 0)
PY
    then
      FAIL=1
    fi
  fi
fi

if [ "$FAIL" = 0 ]; then
  say "PREFLIGHT OK ($ID in $WT)"
  exit 0
else
  exit 1
fi
