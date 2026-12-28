#!/usr/bin/env bash
# Stop an issue worktree's stack, restore other-issue docs/testing diffs,
# and optionally purge the worktree state directory.
#
#   wt_down.sh <issue-id> [--purge] [--repo <path>]
#
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" PURGE=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --purge) PURGE=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_down.sh <issue-id> [--purge] [--repo <path>]"

if [ -n "$REPO_ARG" ]; then
  load_env "$REPO_ARG"
  MAIN="$FACTORY_MAIN_REPO"
  case "$FACTORY_WORKTREE_ROOT" in
    /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
    *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
  esac
fi

WT="$(wt_dir "$ID")"
SD="$(state_dir "$ID")"

if [ -d "$WT" ]; then
  if [ -n "${FACTORY_STACK_DOWN_CMD:-}" ]; then
    (cd "$WT" && eval "$FACTORY_STACK_DOWN_CMD") || warn "stack down command returned non-zero"
  fi
  restore_other_testing_files "$WT" "$ID"
fi

if [ "$PURGE" = 1 ] && [ -d "$SD" ]; then
  rm -rf "$SD"
  say "purged state dir $SD"
fi

say "DOWN $ID"
