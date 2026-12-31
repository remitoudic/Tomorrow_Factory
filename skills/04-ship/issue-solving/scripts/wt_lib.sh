#!/usr/bin/env bash
# Shared helper functions for issue-solving worktree scripts.
# Compatible with macOS bash 3.2. Intended to be sourced.

# An exported CDPATH would send cd to another folder.
unset CDPATH
WT_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FACTORY_ENV_SH=""
for candidate in \
  "$WT_SCRIPTS_DIR/../../../../scripts/factory_env.sh" \
  "$WT_SCRIPTS_DIR/../../../scripts/factory_env.sh"; do
  if [ -f "$candidate" ]; then
    FACTORY_ENV_SH="$candidate"
    break
  fi
done

if [ -n "$FACTORY_ENV_SH" ]; then
  # shellcheck disable=SC1090
  . "$FACTORY_ENV_SH"
  say() { factory_say "$@"; }
  warn() { factory_warn "$@"; }
  die() { factory_die "$@"; }
  load_env() { factory_load_env "${1:-}"; }
else
  say() { printf '%s\n' "$*"; }
  warn() { printf 'WARN: %s\n' "$*" >&2; }
  die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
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
  load_env() {
    local r="${1:-}"
    unset CDPATH GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
    if [ -n "$r" ]; then
      [ -d "$r" ] || die "repo directory not found: $r"
    else
      r="${FACTORY_MAIN_REPO:-.}"
    fi
    r="$(main_checkout "$r")" || die "not inside a git repository: ${1:-$PWD}"
    export FACTORY_MAIN_REPO="$r"
    if [ -n "${FACTORY_ENV_REPO:-}" ] && [ "$FACTORY_ENV_REPO" != "$r" ]; then
      unset FACTORY_ENV_REPO FACTORY_DEFAULT_BRANCH FACTORY_SPEC_DIR
    fi
    export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
    export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
    export FACTORY_WORKTREE_ROOT="${FACTORY_WORKTREE_ROOT:-..}"
    export FACTORY_WORKTREE_PREFIX="${FACTORY_WORKTREE_PREFIX:-wt}"
    export FACTORY_STATE_ROOT="${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}"
    # Like factory_state_dir in factory_env.sh.
    FACTORY_REPO_STATE="$FACTORY_STATE_ROOT/$(printf '%s' "$(basename "$r")" | LC_ALL=C tr -c 'A-Za-z0-9_-' '-')-$(printf '%s' "$r" | cksum | cut -d ' ' -f 1)"
    export FACTORY_REPO_STATE
  }
fi

# wt_init [<repo>]: load settings and set MAIN, STATE_ROOT, and PARENT.
# Call it once, after parsing arguments, so that --repo selects both the
# repository and its factory.config.env.
wt_init() {
  load_env "${1:-}"
  MAIN="$FACTORY_MAIN_REPO"
  STATE_ROOT="$FACTORY_REPO_STATE"
  case "$FACTORY_WORKTREE_ROOT" in
    /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
    *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
  esac
}

issue_num() {
  local raw="$1"
  local num
  num="$(printf '%s' "$raw" | sed -nE 's/^([0-9]+).*/\1/p')"
  printf '%s' "${num:-0}"
}

# check_id <id>: stop when the issue ID is not safe to use in folder and branch names.
# IDs do not have to be numbers: the E2E skill uses "e2e".
check_id() {
  case "$1" in
    [!A-Za-z0-9]*|*[!A-Za-z0-9._-]*|"") die "invalid issue id: '$1' (use letters, digits, '.', '_', and '-', and start with a letter or digit)" ;;
  esac
}

# state_dir <id>: the state folder of a worktree. Moves it from the old layout, where all
# repositories shared one folder, when its env file names a worktree of this repository.
state_dir() {
  local old="$FACTORY_STATE_ROOT/$1" wt
  if [ ! -e "$STATE_ROOT/$1" ] && [ -f "$old/env" ]; then
    wt="$(sed -n 's/^export WT_DIR="\(.*\)"$/\1/p' "$old/env")"
    if [ -d "$wt" ] && [ "$(git_data_dir "$wt")" = "$(git_data_dir "$MAIN")" ]; then
      mkdir -p "$STATE_ROOT"
      mv "$old" "$STATE_ROOT/$1"
      { grep -v '^export WT_LOG_DIR=' "$STATE_ROOT/$1/env"; printf 'export WT_LOG_DIR="%s"\n' "$STATE_ROOT/$1"; } > "$STATE_ROOT/$1/env.new"
      mv "$STATE_ROOT/$1/env.new" "$STATE_ROOT/$1/env"
    fi
  fi
  printf '%s/%s' "$STATE_ROOT" "$1"
}

# git_data_dir <dir>: the git folder that a checkout shares with its worktrees.
git_data_dir() {
  (cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P) 2>/dev/null
}

# wt_dir <id>: the folder of a worktree. An existing one can be elsewhere, for example
# next to a symlink of the main checkout.
wt_dir() {
  local name="$FACTORY_WORKTREE_PREFIX-$1" line
  if [ ! -d "$PARENT/$name" ]; then
    while IFS= read -r line; do
      case "$line" in "worktree "*"/$name") [ -d "${line#worktree }" ] && { printf '%s' "${line#worktree }"; return 0; } ;; esac
    done <<EOF
$(git -C "$MAIN" worktree list --porcelain 2>/dev/null)
EOF
  fi
  printf '%s/%s' "$PARENT" "$name"
}

# compose_project <id>: a Compose project name unique to this repository and worktree.
compose_project() {
  local sum
  sum="$(printf '%s' "$MAIN" | cksum | cut -d ' ' -f 1)"
  printf 'wt-%s-%s-%s' "$(basename "$MAIN")" "$sum" "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9_-]/-/g'
}

# fill_ports <text>: replace {APP_PORT} and {BACKEND_PORT}.
fill_ports() {
  printf '%s' "$1" | sed -e "s/{APP_PORT}/$APP_PORT/g" -e "s/{BACKEND_PORT}/$BACKEND_PORT/g"
}

# use_worktree_env <id>: load the worktree's saved addresses into this process, so
# that commands see its own URLs and not the templates from factory.config.env.
use_worktree_env() {
  local env_file
  env_file="$(state_dir "$1")/env"
  if [ -f "$env_file" ]; then
    # shellcheck disable=SC1090
    . "$env_file"
    export FACTORY_APP_URL="$BASE_URL" FACTORY_BACKEND_URL="$BACKEND_URL" FACTORY_HEALTH_URL="${HEALTH_URL:-}"
  fi
  COMPOSE_PROJECT_NAME="$(compose_project "$1")"
  export COMPOSE_PROJECT_NAME
}

# run_stack <folder> <command>: run a stack command for this worktree. compose_guard
# refuses Compose calls that would touch names shared with other stacks. Returns 97
# after a refusal. Call use_worktree_env first. A command with several steps stops at
# the first failure, unless the caller uses `run_stack ... ||`, where bash turns that off.
run_stack() {
  local rc refused
  # The guard is found through PATH, so it cannot check a full path. Only the program of a
  # command counts (after VAR=value, sudo, env, or exec), not a folder named docker.
  if grep -qE '(^|[;&|(])[[:space:]]*(([A-Za-z_]+=[^[:space:]]*|sudo|env|exec)[[:space:]]+)*[^[:space:]=]*/docker(-compose[[:space:]]|[[:space:]]+(compose|-))' <<< "$2"; then
    warn "refused a stack command, because it calls Docker with a full path: $2"
    return 97
  fi
  refused="$(mktemp)"
  (
    set -e
    export PATH="$WT_SCRIPTS_DIR/compose_guard:$PATH" FACTORY_GUARD_FILE="$refused" FACTORY_GUARD_PROJECT="$COMPOSE_PROJECT_NAME"
    cd "$1"
    eval "$2"
  )
  rc=$?
  if [ -s "$refused" ]; then
    warn "refused a Compose command, because other stacks can share these names:"
    sort -u "$refused" >&2
    rc=97
  fi
  rm -f "$refused"
  return "$rc"
}

find_branch() {
  local repo="$1" id="$2" num br=""
  num="$(issue_num "$id")"
  [ -d "$repo" ] || return 0
  for prefix in "feat/${id}-" "fix/${id}-" "fix/issue-${id}-" "feat/${num}-" "fix/${num}-" "fix/issue-${num}-"; do
    br="$(git -C "$repo" for-each-ref --format='%(refname:short)' "refs/heads/${prefix}*" 2>/dev/null | head -n 1 || true)"
    if [ -n "$br" ]; then
      printf '%s' "$br"
      return 0
    fi
  done
  for prefix in "origin/feat/${id}-" "origin/fix/${id}-" "origin/fix/issue-${id}-" "origin/feat/${num}-" "origin/fix/${num}-"; do
    br="$(git -C "$repo" for-each-ref --format='%(refname:short)' "refs/remotes/${prefix}*" 2>/dev/null | head -n 1 || true)"
    if [ -n "$br" ]; then
      printf '%s' "${br#origin/}"
      return 0
    fi
  done
}

# review_base <repo>: the branch that a change is compared with.
review_base() {
  if git -C "$1" rev-parse -q --verify "refs/remotes/origin/$FACTORY_DEFAULT_BRANCH" >/dev/null; then
    printf 'refs/remotes/origin/%s' "$FACTORY_DEFAULT_BRANCH"
  else
    printf 'refs/heads/%s' "$FACTORY_DEFAULT_BRANCH"
  fi
}

# review_diff <repo> <from> <to> <id> [git diff options]: the differences that a review covers,
# which are all except the files of the issue's own test report.
review_diff() {
  local repo="$1" from="$2" to="$3" dir=":(exclude,glob)docs/testing/issue_$4_manual_checks"
  shift 4
  git -C "$repo" diff --no-ext-diff --no-textconv --no-color --ignore-submodules=none "$@" "$from" "$to" -- . \
    "$dir/report.md" "$dir/bericht.md" "$dir/*.pdf" "$dir/*.png"
}

# review_covers <repo> <reviewed commit> <commit> <id>: true when the commit has the code that
# was reviewed. After a rebase, the reviewed change is replayed on the new base, and the result
# must be the same. That needs git 2.40; with an older git, a rebase needs a new review.
review_covers() {
  local base old_base new_base tree
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null || git -C "$1" fetch -q origin "$2" 2>/dev/null || return 1
  base="$(review_base "$1")"
  old_base="$(git -C "$1" merge-base "$base" "$2" 2>/dev/null)" || return 1
  new_base="$(git -C "$1" merge-base "$base" "$3" 2>/dev/null)" || return 1
  tree="$2"
  if [ "$old_base" != "$new_base" ]; then
    tree="$(git -C "$1" merge-tree --write-tree --merge-base="$old_base" "$new_base" "$2" 2>/dev/null)" || return 1
  fi
  review_diff "$1" "$tree" "$3" "$4" --quiet 2>/dev/null
}

# can_write <repo> <login>: 0 when this person can change the repository, 1 when not, 2 when
# GitHub does not say. The author association of a comment is not enough: MEMBER only means
# membership in the organization. GitHub reports "maintain" as "write".
can_write() {
  local answer
  if answer="$(cd "$1" && gh api "repos/{owner}/{repo}/collaborators/$2/permission" -q .permission 2>&1 </dev/null)"; then
    case "$answer" in admin|write) return 0 ;; read|none) return 1 ;; esac
  else
    case "$answer" in *"HTTP 404"*) return 1 ;; esac  # An app, or an account that was deleted.
  fi
  return 2
}

# review_status <repo> <pr> <commit> <id>: the newest posted review of this code: approved,
# accepted (with open remarks), or rejected. Otherwise outdated, missing, or unknown. Anyone can
# comment on a public pull request, so only people who can change the repository count.
review_status() {
  local list reviewed result login rc status=missing refused=" "
  list="$(cd "$1" && gh pr view "$2" --json comments -q '[.comments[]? | (.author.login // "") as $l | select($l | test("^[A-Za-z0-9_-]+$")) | .body | capture("^<!-- factory-review commit=(?<c>[0-9a-f]{40,64}) result=(?<r>approved|accepted|rejected) -->") | .c + " " + .r + " " + $l] | reverse | .[]' 2>/dev/null)" \
    || { printf unknown; return 0; }
  while read -r reviewed result login; do
    [ -n "$reviewed" ] || continue
    case "$refused" in *" $login "*) continue ;; esac
    rc=0; can_write "$1" "$login" || rc=$?
    case "$rc" in
      0) ;;
      1) refused="$refused$login "; continue ;;
      *) status=unknown; break ;;
    esac
    if review_covers "$1" "$reviewed" "$3" "$4"; then status="$result"; break; fi
    status=outdated
  done <<EOF
$list
EOF
  printf '%s' "$status"
}

restore_other_testing_files() {
  local wt="$1" id="$2" num f
  num="$(issue_num "$id")"
  [ -d "$wt" ] || return 0
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in
      *"issue_${id}_"*|*"issue_${num}_"*) continue ;;
    esac
    git -C "$wt" checkout -- "$f" 2>/dev/null || true
    say "restored other-issue docs/testing file: $f"
  done <<EOF
$(git -C "$wt" -c core.quotePath=false diff --name-only -- docs/testing 2>/dev/null || true)
EOF
}

# set_review_status <repo> <commit> <success|failure> <text>: shows the review result on GitHub as
# the commit status "independent-review", so that a rule of the repository can require it.
set_review_status() {
  (cd "$1" && gh api "repos/{owner}/{repo}/statuses/$2" -f state="$3" -f context=independent-review \
    -f description="${4:0:130}" >/dev/null 2>&1 </dev/null) \
    || { warn "could not set the status independent-review on GitHub; the posted review stays valid"; return 1; }
}

# withdraw_status <repo> <commit> <id>: sets the status to failure on this commit and on the earlier
# commits of the branch with the same code, such as the one before a test report was added.
withdraw_status() {
  local commit try rc=0
  for commit in "$2" $(git -C "$1" rev-list "$(review_base "$1")..$2" 2>/dev/null); do
    [ "$commit" = "$2" ] || review_covers "$1" "$2" "$commit" "$3" || continue
    for try in 1 2 3; do
      if set_review_status "$1" "$commit" failure "Changes needed"; then break; fi
      if [ "$try" = 3 ]; then rc=1; else sleep 1; fi
    done
  done
  return "$rc"
}

# publish_review <repo> <pr> <commit> <id>: sets the status from the newest posted review. Without
# a review of this code nothing is set, and a rule that requires the status blocks the merge.
# A withdrawal posts its comment before its status. So the review is read again after "success"
# is set: either this sees the withdrawal, or the status of the withdrawal comes later.
publish_review() {
  local text
  case "$(review_status "$@")" in
    approved) text="Approved" ;;
    accepted) text="Finished, open remarks accepted" ;;
    rejected) withdraw_status "$1" "$3" "$4"; return ;;
    unknown) warn "could not read the independent review, so its status is not set"; return 1 ;;
    *) return 0 ;;
  esac
  set_review_status "$1" "$3" success "$text" || return 1
  case "$(review_status "$@")" in approved|accepted) return 0 ;; esac
  # Withdrawn, or not certain.
  withdraw_status "$1" "$3" "$4"
}
