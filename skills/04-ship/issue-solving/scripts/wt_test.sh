#!/usr/bin/env bash
# Run configured lint, backend, and frontend test commands inside an issue worktree.
#
#   wt_test.sh <issue-id> [--lint] [--backend] [--frontend] [--repo <path>]
#
# Defaults to running all configured checks when no filter flag is given.
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" RUN_LINT=0 RUN_BE=0 RUN_FE=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lint) RUN_LINT=1 ;;
    --backend) RUN_BE=1 ;;
    --frontend) RUN_FE=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_test.sh <issue-id> [--lint] [--backend] [--frontend]"

if [ "$RUN_LINT" = 0 ] && [ "$RUN_BE" = 0 ] && [ "$RUN_FE" = 0 ]; then
  RUN_LINT=1; RUN_BE=1; RUN_FE=1
fi

if [ -n "$REPO_ARG" ]; then
  load_env "$REPO_ARG"
  MAIN="$FACTORY_MAIN_REPO"
  case "$FACTORY_WORKTREE_ROOT" in
    /*) PARENT="$FACTORY_WORKTREE_ROOT" ;;
    *) PARENT="$(cd "$MAIN" && cd "$FACTORY_WORKTREE_ROOT" && pwd)" ;;
  esac
fi

WT="$(wt_dir "$ID")"
[ -d "$WT" ] || die "worktree not found: $WT"
SD="$(state_dir "$ID")"
[ -f "$SD/env" ] && . "$SD/env"

cd "$WT"
if [ "$RUN_LINT" = 1 ] && [ -n "${FACTORY_LINT_CMD:-}" ]; then
  say "Running lint: $FACTORY_LINT_CMD"
  eval "$FACTORY_LINT_CMD"
fi
if [ "$RUN_BE" = 1 ] && [ -n "${FACTORY_BACKEND_TEST_CMD:-}" ]; then
  say "Running backend tests: $FACTORY_BACKEND_TEST_CMD"
  eval "$FACTORY_BACKEND_TEST_CMD"
fi
if [ "$RUN_FE" = 1 ] && [ -n "${FACTORY_FRONTEND_TEST_CMD:-}" ]; then
  say "Running frontend tests: $FACTORY_FRONTEND_TEST_CMD"
  eval "$FACTORY_FRONTEND_TEST_CMD"
fi
say "TESTS OK ($ID)"
