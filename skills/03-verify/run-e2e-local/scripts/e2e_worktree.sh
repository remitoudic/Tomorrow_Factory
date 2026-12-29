#!/usr/bin/env bash
# Create or reuse ${FACTORY_WORKTREE_ROOT}/${FACTORY_WORKTREE_PREFIX}-e2e on a
# fresh branch from origin/${FACTORY_DEFAULT_BRANCH}.
#
#   e2e_worktree.sh [--repo <path>]
#
# Prints the worktree path and branch. Refuses when an existing worktree has
# uncommitted changes. Compatible with macOS bash 3.2.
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
  }
fi

REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo)
      shift
      [ $# -gt 0 ] || factory_die "--repo requires a directory path"
      REPO_ARG="$1"
      ;;
    -h|--help)
      sed -n '2,9p' "$0"
      exit 0
      ;;
    *) factory_die "unknown argument: $1" ;;
  esac
  shift
done

command -v git >/dev/null 2>&1 || factory_die "git is required"

factory_load_env "$REPO_ARG"
MAIN="$FACTORY_MAIN_REPO"
[ -d "$MAIN/.git" ] || [ -f "$MAIN/.git" ] || factory_die "git checkout not found: $MAIN"

case "$FACTORY_WORKTREE_ROOT" in
  /*) WT_PARENT="$FACTORY_WORKTREE_ROOT" ;;
  *) WT_PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
esac

WT="$WT_PARENT/${FACTORY_WORKTREE_PREFIX}-e2e"

BASE_REF="$FACTORY_DEFAULT_BRANCH"
if git -C "$MAIN" remote get-url origin >/dev/null 2>&1; then
  git -C "$MAIN" fetch -q origin
  if git -C "$MAIN" show-ref --verify --quiet "refs/remotes/origin/${FACTORY_DEFAULT_BRANCH}"; then
    BASE_REF="origin/${FACTORY_DEFAULT_BRANCH}"
  fi
fi

taken() {
  git -C "$MAIN" show-ref --verify --quiet "refs/heads/$1" \
    || git -C "$MAIN" show-ref --verify --quiet "refs/remotes/origin/$1"
}

BASE="fix/e2e-$(date +%Y%m%d)"
BRANCH="$BASE"
n=2
while taken "$BRANCH"; do
  BRANCH="$BASE-$n"
  n=$((n + 1))
done

if [ -e "$WT" ]; then
  git -C "$WT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || factory_die "$WT exists but is not a git worktree"
  DIRTY="$(git -C "$WT" status --porcelain)"
  [ -z "$DIRTY" ] || factory_die "$WT has uncommitted changes:
$DIRTY"
  git -C "$WT" switch -q --no-track -c "$BRANCH" "$BASE_REF"
else
  git -C "$MAIN" worktree add -q --no-track -b "$BRANCH" "$WT" "$BASE_REF"
fi

if [ -f "$MAIN/.env" ] && [ ! -e "$WT/.env" ]; then
  cp "$MAIN/.env" "$WT/.env"
fi
if [ -f "$MAIN/factory.config.env" ] && [ ! -e "$WT/factory.config.env" ]; then
  cp "$MAIN/factory.config.env" "$WT/factory.config.env"
fi
if [ -d "$MAIN/node_modules" ] && [ ! -e "$WT/node_modules" ]; then
  ln -s "$MAIN/node_modules" "$WT/node_modules"
fi
if [ -d "$MAIN/tests/e2e/node_modules" ] && [ ! -e "$WT/tests/e2e/node_modules" ]; then
  mkdir -p "$WT/tests/e2e"
  ln -s "$MAIN/tests/e2e/node_modules" "$WT/tests/e2e/node_modules"
fi

printf 'worktree %s\nbranch   %s\n' "$WT" "$BRANCH"
if [ -n "$(git -C "$MAIN" status --porcelain)" ]; then
  printf 'NOTE: %s has uncommitted changes (not copied):\n' "$MAIN"
  git -C "$MAIN" status --short
fi
