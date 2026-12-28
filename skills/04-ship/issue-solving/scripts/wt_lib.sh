#!/usr/bin/env bash
# Shared helper functions for issue-solving worktree scripts.
# Compatible with macOS bash 3.2. Intended to be sourced.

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
  load_env() {
    local r="${1:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
    export FACTORY_MAIN_REPO="${FACTORY_MAIN_REPO:-$r}"
    export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
    export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
    export FACTORY_WORKTREE_ROOT="${FACTORY_WORKTREE_ROOT:-..}"
    export FACTORY_WORKTREE_PREFIX="${FACTORY_WORKTREE_PREFIX:-wt}"
    export FACTORY_STATE_ROOT="${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}"
  }
fi

load_env "${FACTORY_MAIN_REPO:-}"
MAIN="$FACTORY_MAIN_REPO"
STATE_ROOT="$FACTORY_STATE_ROOT"

case "$FACTORY_WORKTREE_ROOT" in
  /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
  *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
esac

issue_num() {
  local raw="$1"
  local num
  num="$(printf '%s' "$raw" | sed -nE 's/^([0-9]+).*/\1/p')"
  printf '%s' "${num:-0}"
}

state_dir() {
  printf '%s/%s' "$STATE_ROOT" "$1"
}

wt_dir() {
  printf '%s/%s-%s' "$PARENT" "$FACTORY_WORKTREE_PREFIX" "$1"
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
