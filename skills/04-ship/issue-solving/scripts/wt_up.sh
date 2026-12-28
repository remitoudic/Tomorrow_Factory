#!/usr/bin/env bash
# Provision or reuse an isolated issue worktree and write its runtime env file.
#
#   wt_up.sh <issue-id> [<short-title>] [--prefix feat|fix] [--worktree-only] [--restart] [--repo <path>]
#
# Writes ${FACTORY_STATE_ROOT}/<id>/env and starts $FACTORY_STACK_UP_CMD unless --worktree-only.
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" SLUG="" PREFIX="feat" WORKTREE_ONLY=0 RESTART=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) shift; PREFIX="${1:?--prefix requires feat or fix}" ;;
    --worktree-only) WORKTREE_ONLY=1 ;;
    --restart) RESTART=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *)
      if [ -z "$ID" ]; then ID="$1"
      elif [ -z "$SLUG" ]; then SLUG="$1"
      else die "unexpected argument: $1"
      fi
      ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_up.sh <issue-id> [<short-title>] [--prefix feat|fix] [--worktree-only] [--restart]"

if [ -n "$REPO_ARG" ]; then
  load_env "$REPO_ARG"
  MAIN="$FACTORY_MAIN_REPO"
  case "$FACTORY_WORKTREE_ROOT" in
    /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
    *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
  esac
fi

[ -d "$MAIN/.git" ] || [ -f "$MAIN/.git" ] || die "git checkout not found: $MAIN"

BASE_REF="$FACTORY_DEFAULT_BRANCH"
if git -C "$MAIN" remote get-url origin >/dev/null 2>&1; then
  git -C "$MAIN" fetch -q origin 2>/dev/null || true
  if git -C "$MAIN" show-ref --verify --quiet "refs/remotes/origin/${FACTORY_DEFAULT_BRANCH}"; then
    BASE_REF="origin/${FACTORY_DEFAULT_BRANCH}"
  fi
fi

WT="$(wt_dir "$ID")"
BR="$(find_branch "$MAIN" "$ID")"
if [ -z "$BR" ]; then
  [ -n "$SLUG" ] || SLUG="issue-$ID"
  BR="${PREFIX}/${ID}-${SLUG}"
fi

if [ -d "$WT" ]; then
  say "reusing worktree $WT ($(git -C "$WT" branch --show-current 2>/dev/null || echo 'detached'))"
else
  if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$BR"; then
    git -C "$MAIN" worktree add -q "$WT" "$BR"
  elif git -C "$MAIN" show-ref --verify --quiet "refs/remotes/origin/$BR"; then
    git -C "$MAIN" worktree add -q --track -b "$BR" "$WT" "origin/$BR"
  else
    git -C "$MAIN" worktree add -q --no-track -b "$BR" "$WT" "$BASE_REF"
  fi
  say "created worktree $WT on branch $BR"
fi

if [ -f "$MAIN/factory.config.env" ] && [ ! -e "$WT/factory.config.env" ]; then
  cp "$MAIN/factory.config.env" "$WT/factory.config.env"
fi
if [ -d "$MAIN/node_modules" ] && [ ! -e "$WT/node_modules" ]; then
  ln -s "$MAIN/node_modules" "$WT/node_modules"
fi

SD="$(state_dir "$ID")"
mkdir -p "$SD"
cat > "$SD/env" <<EOF
export ISSUE_ID="$ID"
export WT_DIR="$WT"
export WT_LOG_DIR="$SD"
export BASE_URL="${FACTORY_APP_URL:-http://localhost:3000}"
export BACKEND_URL="${FACTORY_HEALTH_URL:-http://localhost:8000/health}"
export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
EOF
say "wrote $SD/env"

if [ "$WORKTREE_ONLY" = 1 ]; then
  say "READY (worktree-only) $WT"
  exit 0
fi

if [ "$RESTART" = 1 ] && [ -n "${FACTORY_STACK_DOWN_CMD:-}" ]; then
  (cd "$WT" && eval "$FACTORY_STACK_DOWN_CMD") || true
fi

if [ -n "${FACTORY_STACK_UP_CMD:-}" ]; then
  (cd "$WT" && eval "$FACTORY_STACK_UP_CMD")
fi

say "READY $WT"
