#!/usr/bin/env bash
# Provision or reuse an isolated issue worktree and write its runtime env file.
#
#   wt_up.sh <issue-id> [<short-title>] [--prefix feat|fix] [--worktree-only]
#            [--restart] [--reset-db] [--repo <path>]
#
# Reserves free ports for the worktree, writes its env file (see wt_env.sh), starts
# $FACTORY_STACK_UP_CMD unless --worktree-only, and waits until the app responds.
#   --restart   run FACTORY_STACK_RESTART_CMD, or FACTORY_STACK_UP_CMD when it is empty
#   --reset-db  run FACTORY_DB_RESET_CMD, then start the stack
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" SLUG="" PREFIX="feat" WORKTREE_ONLY=0 RESTART=0 RESET_DB=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) shift; PREFIX="${1:?--prefix requires feat or fix}" ;;
    --worktree-only) WORKTREE_ONLY=1 ;;
    --restart) RESTART=1 ;;
    --reset-db) RESET_DB=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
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
[ -n "$ID" ] || die "usage: wt_up.sh <issue-id> [<short-title>] [--prefix feat|fix] [--worktree-only] [--restart] [--reset-db]"
check_id "$ID"

wt_init "$REPO_ARG"
if [ "$RESET_DB" = 1 ]; then
  [ "$WORKTREE_ONLY" = 0 ] || die "--reset-db cannot be combined with --worktree-only"
  [ -n "${FACTORY_DB_RESET_CMD:-}" ] || die "--reset-db needs FACTORY_DB_RESET_CMD in factory.config.env"
fi

START_CMD="${FACTORY_STACK_UP_CMD:-}"
if [ "$RESTART" = 1 ] && [ "$RESET_DB" = 0 ]; then
  # Never fall back to the stop command: it can delete the data.
  START_CMD="${FACTORY_STACK_RESTART_CMD:-$START_CMD}"
fi

# With a fixed address, any other app that answers there would look like this stack.
for setting in FACTORY_APP_URL FACTORY_BACKEND_URL FACTORY_HEALTH_URL; do
  value=""
  eval "value=\${$setting:-}"
  # Only the host and port count: a placeholder in the path does not separate worktrees.
  host="${value#*://}"
  host="${host%%[/?#]*}"
  case "$host" in
    ""|*"{APP_PORT}"*|*"{BACKEND_PORT}"*) continue ;;
  esac
  problem="$setting has a fixed address ($value), so all worktrees share it; use {APP_PORT} or {BACKEND_PORT}"
  if [ "$WORKTREE_ONLY" = 1 ] || [ -z "$START_CMD" ]; then warn "$problem"; else die "$problem"; fi
done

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

if [ -f "$MAIN/.env" ] && [ ! -e "$WT/.env" ]; then
  if git -C "$WT" check-ignore -q .env; then
    cp "$MAIN/.env" "$WT/.env"
  else
    warn ".env was not copied, because git does not ignore it and it could be committed"
  fi
fi

SD="$(state_dir "$ID")"
mkdir -p "$SD"
/usr/bin/python3 "$WT_SCRIPTS_DIR/allocate_ports.py" "$SD/ports" "$FACTORY_STATE_ROOT" "${FACTORY_PORT_START:-20000}" APP_PORT BACKEND_PORT \
  || die "could not reserve ports for $ID"
. "$SD/ports"

BASE_URL="http://localhost:$APP_PORT"
[ -z "${FACTORY_APP_URL:-}" ] || BASE_URL="$(fill_ports "$FACTORY_APP_URL")"
HEALTH_URL="$(fill_ports "${FACTORY_HEALTH_URL:-$BASE_URL}")"
if [ -n "${FACTORY_BACKEND_URL:-}" ]; then
  BACKEND_URL="$(fill_ports "$FACTORY_BACKEND_URL")"
elif [ -n "${FACTORY_HEALTH_URL:-}" ]; then
  BACKEND_URL="$(printf '%s' "$HEALTH_URL" | sed -E 's#^(([A-Za-z]+://)?[^/]+).*#\1#')"
else
  BACKEND_URL="http://localhost:$BACKEND_PORT"
fi

cat > "$SD/env" <<EOF
export ISSUE_ID="$ID"
export WT_DIR="$WT"
export WT_LOG_DIR="$SD"
export APP_PORT="$APP_PORT"
export BACKEND_PORT="$BACKEND_PORT"
export COMPOSE_PROJECT_NAME="$(compose_project "$ID")"
export BASE_URL="$BASE_URL"
export BACKEND_URL="$BACKEND_URL"
export HEALTH_URL="$HEALTH_URL"
export FACTORY_ENV_REPO="$MAIN"
export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
EOF
say "wrote $SD/env (app $BASE_URL, backend $BACKEND_URL)"

if [ "$WORKTREE_ONLY" = 1 ]; then
  say "READY (worktree-only) $WT"
  exit 0
fi

use_worktree_env "$ID"
if [ "$RESET_DB" = 1 ]; then
  say "resetting data: $FACTORY_DB_RESET_CMD"
  run_stack "$WT" "$FACTORY_DB_RESET_CMD" || die "FACTORY_DB_RESET_CMD failed"
fi

if [ -z "$START_CMD" ]; then
  say "READY $WT (FACTORY_STACK_UP_CMD is not set, so nothing was started)"
  exit 0
fi
set +e
run_stack "$WT" "$START_CMD"
rc=$?
set -e
[ "$rc" = 0 ] || die "the stack command failed: $START_CMD"

TIMEOUT="${FACTORY_HEALTH_TIMEOUT_SECONDS:-120}"
say "waiting up to ${TIMEOUT}s for $HEALTH_URL"
DEADLINE=$((SECONDS + TIMEOUT))
until curl -fsS -o /dev/null --max-time 5 "$HEALTH_URL" 2>/dev/null; do
  [ "$SECONDS" -lt "$DEADLINE" ] || die "the app did not respond at $HEALTH_URL within ${TIMEOUT}s; the stack was left running so you can read its logs"
  sleep 1
done

say "READY $WT ($BASE_URL)"
