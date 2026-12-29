#!/usr/bin/env bash
# Remove merged git worktrees, leftover state directories, and merged local
# feature branches using settings from factory.config.env.
#
#   clean_wt.sh [--dry-run] [--apply] [--repo <path>] [id ...]
#
# Defaults to --dry-run unless --apply is passed.
# Fail-closed: never removes the main checkout, open PRs, unmerged branches,
# commits added after a merge, PRs merged into another branch, worktrees without
# commits (unless their ID is passed), or worktrees holding uncommitted product
# changes. Exits 1 when a planned removal was stopped.
# Compatible with macOS bash 3.2.
set -euo pipefail

# An exported CDPATH would send cd to another folder.
unset CDPATH
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
FACTORY_ENV_SH=""
for candidate in \
  "$SCRIPT_DIR/../../../../scripts/factory_env.sh" \
  "$SCRIPT_DIR/../../../scripts/factory_env.sh"; do
  if [ -f "$candidate" ]; then
    FACTORY_ENV_SH="$candidate"
    break
  fi
done

if [ -n "$FACTORY_ENV_SH" ]; then
  # shellcheck disable=SC1090
  . "$FACTORY_ENV_SH"
else
  factory_say() { printf '%s\n' "$*"; }
  factory_warn() { printf 'WARN: %s\n' "$*" >&2; }
  factory_die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
  # The main checkout of <dir>, like factory_main_checkout in factory_env.sh.
  main_checkout() {
    local top common
    top="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || return 1
    common="$(cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P)" || return 1
    # Worktrees and submodules have a .git file instead of a folder.
    [ -f "$top/.git" ] && [ "$(git --git-dir="$common" config --bool core.bare)" != true ] && top="${common%/.git}"
    # A submodule keeps its git data elsewhere and records its folder.
    if [ ! -e "$top/.git" ]; then
      top="$(git --git-dir="$common" config core.worktree)" && top="$(cd "$common" && cd "$top" && pwd -P)" \
        || top="$(git -C "$1" rev-parse --show-toplevel)"
    fi
    printf '%s\n' "$top"
  }
  factory_load_env() {
    unset CDPATH GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
    local r="${1:-${FACTORY_MAIN_REPO:-.}}"
    r="$(main_checkout "$r")" || factory_die "not inside a git repository: ${1:-$PWD}"
    export FACTORY_MAIN_REPO="$r"
    if [ -n "${FACTORY_ENV_REPO:-}" ] && [ "$FACTORY_ENV_REPO" != "$r" ]; then
      unset FACTORY_ENV_REPO FACTORY_DEFAULT_BRANCH FACTORY_SPEC_DIR
    fi
    export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
    export FACTORY_WORKTREE_ROOT="${FACTORY_WORKTREE_ROOT:-..}"
    export FACTORY_WORKTREE_PREFIX="${FACTORY_WORKTREE_PREFIX:-wt}"
    export FACTORY_STATE_ROOT="${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}"
    # Like factory_state_dir in factory_env.sh.
    FACTORY_REPO_STATE="$FACTORY_STATE_ROOT/$(printf '%s' "$(basename "$r")" | LC_ALL=C tr -c 'A-Za-z0-9_-' '-')-$(printf '%s' "$r" | cksum | cut -d ' ' -f 1)"
    export FACTORY_REPO_STATE
  }
fi

APPLY=0
REPO_ARG=""
ONLY_IDS=""

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) APPLY=0 ;;
    --apply) APPLY=1 ;;
    --repo)
      shift
      [ $# -gt 0 ] || factory_die "--repo requires a directory path"
      REPO_ARG="$1"
      ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    -*) factory_die "unknown flag: $1" ;;
    *) ONLY_IDS="${ONLY_IDS}${ONLY_IDS:+$'\n'}$1" ;;
  esac
  shift
done

command -v git >/dev/null 2>&1 || factory_die "git is required"

factory_load_env "$REPO_ARG"
MAIN_DIR="$FACTORY_MAIN_REPO"
[ -d "$MAIN_DIR/.git" ] || [ -f "$MAIN_DIR/.git" ] || factory_die "git checkout not found: $MAIN_DIR"

case "$FACTORY_WORKTREE_ROOT" in
  /*) WT_PARENT="$FACTORY_WORKTREE_ROOT" ;;
  *) WT_PARENT="$(cd "$MAIN_DIR" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
esac

id_wanted() {
  local id="$1" line
  [ -n "$ONLY_IDS" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    [ "$line" = "$id" ] && return 0
  done <<EOF
$ONLY_IDS
EOF
  return 1
}

line_in_list() {
  local needle="$1" list="$2" line
  [ -n "$needle" ] || return 1
  [ -n "$list" ] || return 1
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    [ "$line" = "$needle" ] && return 0
  done <<EOF
$list
EOF
  return 1
}

is_artefact_path() {
  local p="$1"
  case "$p" in
    */) return 1 ;; # git lists a nested repository this way, and it can hold commits
    tests/e2e/test-results/*|tests/e2e/test-results) return 0 ;;
    tests/e2e/playwright-report/*|tests/e2e/playwright-report) return 0 ;;
    playwright-report/*|playwright-report) return 0 ;;
    test-results/*|test-results) return 0 ;;
    reports/*|reports|screenshots/*|screenshots) return 0 ;;
    *.log|.env) return 0 ;;
  esac
  return 1
}

# Prints clean, artefacts, or dirty. Only untracked files can be artefacts: a
# change to a tracked file is always work.
worktree_dirty_kind() {
  local wt="$1" line path kind="clean"
  # Git does not report another repository inside an ignored folder.
  if [ -n "$(cd "$wt" 2>/dev/null && find . -name node_modules -prune -o -name .git ! -path ./.git -print 2>/dev/null)" ]; then
    printf 'dirty'
    return 0
  fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    path="${line#???}"
    # git quotes paths that contain spaces.
    path="${path#\"}"
    path="${path%\"}"
    if [ "${line%"${line#??}"}" = "??" ] && is_artefact_path "$path"; then
      [ "$kind" = "clean" ] && kind="artefacts"
    else
      printf 'dirty'
      return 0
    fi
  done <<EOF
$(git -C "$wt" status --porcelain --untracked-files=all 2>/dev/null || echo '?? unknown')
EOF
  printf '%s' "$kind"
}

# pr_state_for_branch <repo> <branch> <local head>: prints state, number, url, and
# head commit. A PR merged into another branch than the default one is ignored.
pr_state_for_branch() {
  local repo_dir="$1" br="$2" head="$3" json
  if ! command -v gh >/dev/null 2>&1; then
    printf 'NONE\t\t\t'
    return 0
  fi
  json="$(cd "$repo_dir" && gh pr list --head "$br" --state all --limit 20 \
    --json number,state,url,headRefOid,baseRefName 2>/dev/null || true)"
  [ -n "$json" ] || { printf 'NONE\t\t\t'; return 0; }
  printf '%s' "$json" | /usr/bin/python3 -c '
import json, sys
base, head = sys.argv[1:3]
try:
    rows = json.load(sys.stdin)
except Exception:
    print("NONE\t\t\t")
    raise SystemExit(0)
open_rows = [r for r in rows if r.get("state") == "OPEN"]
merged = [r for r in rows if r.get("state") == "MERGED" and r.get("baseRefName") == base]
merged.sort(key=lambda r: r.get("headRefOid") != head)
if not open_rows and not merged:
    print("NONE\t\t\t")
    raise SystemExit(0)
pick = (open_rows or merged)[0]
print("%s\t%s\t%s\t%s" % (pick.get("state") or "NONE", pick.get("number") or "", pick.get("url") or "", pick.get("headRefOid") or ""))
' "$FACTORY_DEFAULT_BRANCH" "$head"
}

# True when every commit of <head> is part of the merged PR or the merge target.
merged_pr_contains() {
  local head="$1" pr_head="$2" pr_num="$3"
  [ -n "$head" ] || return 1
  [ "$head" = "$pr_head" ] && return 0
  git -C "$MAIN_DIR" merge-base --is-ancestor "$head" "$MERGE_TARGET" 2>/dev/null && return 0
  [ -n "$pr_head" ] || return 1
  if ! git -C "$MAIN_DIR" cat-file -e "${pr_head}^{commit}" 2>/dev/null; then
    git -C "$MAIN_DIR" fetch -q origin "refs/pull/${pr_num}/head" 2>/dev/null || return 1
  fi
  git -C "$MAIN_DIR" merge-base --is-ancestor "$head" "$pr_head" 2>/dev/null
}

# True when <head> sits on the merge target's own line of history, so the branch
# has no commits of its own. A fast-forwarded branch looks the same and is kept.
has_no_own_commits() {
  git -C "$MAIN_DIR" rev-list --first-parent "$MERGE_TARGET" 2>/dev/null | grep -x "$1" >/dev/null
}

# git_refuses <wt>: print why git would not remove this worktree. Checked before
# the stack is stopped, so that a kept worktree keeps running.
git_refuses() {
  if [ -f "$(git -C "$1" rev-parse --absolute-git-dir)/locked" ]; then
    printf 'the worktree is locked'
  elif git -C "$1" ls-files -s | grep '^160000 ' >/dev/null; then
    printf 'it contains git submodules, remove it by hand'
  fi
}

compose_working_dir() {
  [ -n "${FACTORY_COMPOSE_PROJECT:-}" ] || return 0
  command -v docker >/dev/null 2>&1 || return 0
  docker ps --filter "label=com.docker.compose.project=${FACTORY_COMPOSE_PROJECT}" \
    --format '{{.Label "com.docker.compose.project.working_dir"}}' 2>/dev/null | head -n 1 || true
}

factory_say "=== clean_wt.sh ($([ "$APPLY" = 1 ] && echo APPLY || echo DRY-RUN)) ==="
factory_say "  repo: $MAIN_DIR (prefix=${FACTORY_WORKTREE_PREFIX}-*, base=${FACTORY_DEFAULT_BRANCH})"

MERGE_TARGET="$FACTORY_DEFAULT_BRANCH"
if git -C "$MAIN_DIR" remote get-url origin >/dev/null 2>&1; then
  if git -C "$MAIN_DIR" fetch origin --quiet 2>/dev/null; then
    if git -C "$MAIN_DIR" rev-parse --verify "origin/${FACTORY_DEFAULT_BRANCH}" >/dev/null 2>&1; then
      MERGE_TARGET="origin/${FACTORY_DEFAULT_BRANCH}"
    fi
  else
    factory_warn "git fetch origin failed; checking against local branch ${FACTORY_DEFAULT_BRANCH}"
  fi
fi

REMOVE_WTS=""
REMOVE_META=""
KEEP_LINES=""
REBUILD_STACK=0
COMPOSE_DIR="$(compose_working_dir)"

classify_worktree() {
  local wt="$1" id="$2"
  local br head dirty pr_line pr_state pr_num pr_url pr_head reason
  id_wanted "$id" || return 0
  [ -d "$wt" ] || return 0

  br="$(git -C "$wt" branch --show-current 2>/dev/null || true)"
  head="$(git -C "$wt" rev-parse HEAD 2>/dev/null || true)"
  dirty="$(worktree_dirty_kind "$wt")"
  pr_line="$(pr_state_for_branch "$MAIN_DIR" "$br" "$head")"
  pr_state="${pr_line%%$'\t'*}"
  pr_num="$(printf '%s' "$pr_line" | awk -F'\t' '{print $2}')"
  pr_url="$(printf '%s' "$pr_line" | awk -F'\t' '{print $3}')"
  pr_head="$(printf '%s' "$pr_line" | awk -F'\t' '{print $4}')"

  reason=""
  if [ -z "$br" ]; then
    reason="detached HEAD"
  elif [ "$pr_state" = "OPEN" ]; then
    reason="PR #$pr_num still open"
  elif [ -z "$ONLY_IDS" ] && has_no_own_commits "$head"; then
    # Also when a merged PR has this branch name: it can be an older one.
    reason="no commits yet (pass its ID to remove it)"
  elif [ "$pr_state" = "MERGED" ]; then
    merged_pr_contains "$head" "$pr_head" "$pr_num" || reason="commits after merge of PR #$pr_num"
  elif ! git -C "$MAIN_DIR" merge-base --is-ancestor "$head" "$MERGE_TARGET" 2>/dev/null; then
    reason="not merged into $MERGE_TARGET"
  fi

  if [ -z "$reason" ] && [ "$dirty" = "dirty" ]; then
    reason="uncommitted product changes"
  fi
  [ -n "$reason" ] || reason="$(git_refuses "$wt")"

  if [ -n "$reason" ]; then
    KEEP_LINES="${KEEP_LINES}${KEEP_LINES:+$'\n'}KEEP $wt ($br): $reason"
    return 0
  fi

  REMOVE_WTS="${REMOVE_WTS}${REMOVE_WTS:+$'\n'}$wt"
  REMOVE_META="${REMOVE_META}${REMOVE_META:+$'\n'}$wt|$id|$br|$dirty|$pr_num|$pr_url|$head"
  if [ -n "$COMPOSE_DIR" ] && [ "$COMPOSE_DIR" = "$wt" ]; then
    REBUILD_STACK=1
  fi
}

while IFS= read -r path; do
  [ -n "$path" ] || continue
  [ "$path" = "$MAIN_DIR" ] && continue
  base="$(basename "$path")"
  case "$base" in
    "${FACTORY_WORKTREE_PREFIX}-"*)
      id="${base#${FACTORY_WORKTREE_PREFIX}-}"
      classify_worktree "$path" "$id"
      ;;
  esac
done <<EOF
$(git -C "$MAIN_DIR" worktree list --porcelain | awk '/^worktree /{print $2}')
EOF

while IFS= read -r line; do
  [ -n "$line" ] && factory_say "  $line"
done <<EOF
$KEEP_LINES
EOF

if [ -z "$REMOVE_WTS" ]; then
  factory_say "  no merged worktrees to remove"
else
  while IFS='|' read -r wt id br dirty pr_num pr_url head; do
    [ -n "$wt" ] || continue
    extra=""
    [ "$dirty" = "artefacts" ] && extra=" (force: leftover test artefacts)"
    if [ -n "$pr_num" ]; then
      factory_say "  REMOVE $wt  branch=$br  PR #$pr_num$extra"
    else
      factory_say "  REMOVE $wt  branch=$br$extra"
    fi
  done <<EOF
$REMOVE_META
EOF
fi

LIVE_IDS=""
# Git also knows worktrees that are elsewhere, for example next to a symlink of the checkout.
while IFS= read -r wt; do
  case "$(basename "$wt")" in "${FACTORY_WORKTREE_PREFIX}"-*) ;; *) continue ;; esac
  [ -d "$wt" ] || continue
  line_in_list "$wt" "$REMOVE_WTS" && continue
  id="$(basename "$wt")"
  id="${id#${FACTORY_WORKTREE_PREFIX}-}"
  LIVE_IDS="${LIVE_IDS}${LIVE_IDS:+$'\n'}$id"
done <<EOF
$(printf '%s\n' "$WT_PARENT"/"${FACTORY_WORKTREE_PREFIX}"-*; git -C "$MAIN_DIR" worktree list --porcelain | sed -n 's/^worktree //p')
EOF

if [ -d "$FACTORY_REPO_STATE" ]; then
  for cache_entry in "$FACTORY_REPO_STATE"/*; do
    [ -e "$cache_entry" ] || continue
    base="$(basename "$cache_entry")"
    case "$base" in .* ) continue ;; esac
    id_wanted "$base" || continue
    line_in_list "$base" "$LIVE_IDS" && continue
    factory_say "  REMOVE cache $cache_entry"
  done
fi

if [ "$REBUILD_STACK" = 1 ]; then
  factory_say "  REBUILD shared stack from $MAIN_DIR (compose mounted on removed worktree)"
fi

if [ "$APPLY" != 1 ]; then
  factory_say "--- dry-run only; re-run with --apply to remove ---"
  exit 0
fi

# True when nothing was edited or committed in <wt> since it was classified.
unchanged_since_check() {
  [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" = "$2" ] && [ "$(worktree_dirty_kind "$1")" != "dirty" ]
}
STOPPED=0
# stop_removal <wt> <id> <reason>: keep the worktree, its branch, and its state.
stop_removal() {
  factory_warn "KEEP $1: $3"
  LIVE_IDS="${LIVE_IDS}${LIVE_IDS:+$'\n'}$2"
  STOPPED=1
}

# Commands in this loop get </dev/null, otherwise they could swallow the list it reads.
while IFS='|' read -r wt id br dirty pr_num pr_url head; do
  [ -n "$wt" ] || continue
  unchanged_since_check "$wt" "$head" || { stop_removal "$wt" "$id" "it changed after the check"; continue; }
  if [ "$wt" = "$COMPOSE_DIR" ] && [ -n "${FACTORY_STACK_UP_CMD:-}" ]; then
    # Without the variables of a worktree env file that this shell may have sourced.
    (unset APP_PORT BACKEND_PORT COMPOSE_PROJECT_NAME; cd "$MAIN_DIR" && eval "$FACTORY_STACK_UP_CMD") </dev/null
    factory_say "rebuilt shared stack from $MAIN_DIR"
  fi
  if [ -n "${FACTORY_WT_DOWN_SCRIPT:-}" ] && [ -x "${FACTORY_WT_DOWN_SCRIPT}" ]; then
    # No --purge: the state folder is deleted below, once the worktree is really gone.
    "${FACTORY_WT_DOWN_SCRIPT}" "$id" </dev/null || { stop_removal "$wt" "$id" "its stack could not be stopped"; continue; }
  fi
  # The stop script can take a while and can write files, so look again.
  unchanged_since_check "$wt" "$head" || { stop_removal "$wt" "$id" "it changed while its stack was being stopped"; continue; }
  force=""
  [ "$(worktree_dirty_kind "$wt")" = "artefacts" ] && force="--force"
  if ! git -C "$MAIN_DIR" worktree remove $force "$wt"; then
    stop_removal "$wt" "$id" "git refused to remove it"
    continue
  fi
  factory_say "removed worktree $wt"

  if [ -n "$br" ] && [ "$br" != "$FACTORY_DEFAULT_BRANCH" ]; then
    if [ "$(git -C "$MAIN_DIR" rev-parse -q --verify "refs/heads/$br")" = "$head" ] \
      && git -C "$MAIN_DIR" branch -D "$br" >/dev/null 2>&1; then
      factory_say "deleted local branch $br"
    fi
  fi
done <<EOF
$REMOVE_META
EOF

if [ -d "$FACTORY_REPO_STATE" ]; then
  for cache_entry in "$FACTORY_REPO_STATE"/*; do
    [ -e "$cache_entry" ] || continue
    base="$(basename "$cache_entry")"
    case "$base" in .* ) continue ;; esac
    id_wanted "$base" || continue
    line_in_list "$base" "$LIVE_IDS" && continue
    rm -rf "$cache_entry"
    factory_say "removed cache $cache_entry"
  done
fi

git -C "$MAIN_DIR" worktree prune
factory_say "--- remaining worktrees ---"
git -C "$MAIN_DIR" worktree list
[ "$STOPPED" = 0 ] || factory_die "some worktrees were kept, see the warnings above"
factory_say "DONE"
