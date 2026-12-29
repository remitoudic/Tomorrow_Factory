#!/usr/bin/env bash
# Run configured lint, backend, and frontend test commands inside an issue worktree.
#
#   wt_test.sh <issue-id> [--lint] [--backend] [--frontend] [--repo <path>]
#
# Defaults to running all configured checks when no filter flag is given.
# Fails when nothing ran, or when a requested check is not configured.
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" ALL=0 RUN_LINT=0 RUN_BE=0 RUN_FE=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lint) RUN_LINT=1 ;;
    --backend) RUN_BE=1 ;;
    --frontend) RUN_FE=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_test.sh <issue-id> [--lint] [--backend] [--frontend]"
check_id "$ID"

if [ "$RUN_LINT" = 0 ] && [ "$RUN_BE" = 0 ] && [ "$RUN_FE" = 0 ]; then
  RUN_LINT=1; RUN_BE=1; RUN_FE=1; ALL=1
fi

wt_init "$REPO_ARG"

WT="$(wt_dir "$ID")"
[ -d "$WT" ] || die "worktree not found: $WT"
use_worktree_env "$ID"

cd "$WT" || exit 1
RAN=0 SKIPPED=""
# run_check <name> <setting> <command>: a blank or comment-only command is not set.
run_check() {
  if ! printf '%s\n' "$3" | grep -qvE '^[[:space:]]*(#.*)?$'; then
    [ "$ALL" = 1 ] || die "$2 is not configured, so the $1 check cannot run"
    SKIPPED="${SKIPPED}${SKIPPED:+, }$1 ($2 is not set)"
    return 0
  fi
  say "Running $1: $3"
  # In a subshell, so that exit, cd, or set in one command cannot affect the next check.
  (eval "$3")
  RAN=$((RAN + 1))
}
if [ "$RUN_LINT" = 1 ]; then run_check "lint" FACTORY_LINT_CMD "${FACTORY_LINT_CMD:-}"; fi
if [ "$RUN_BE" = 1 ]; then run_check "backend tests" FACTORY_BACKEND_TEST_CMD "${FACTORY_BACKEND_TEST_CMD:-}"; fi
if [ "$RUN_FE" = 1 ]; then run_check "frontend tests" FACTORY_FRONTEND_TEST_CMD "${FACTORY_FRONTEND_TEST_CMD:-}"; fi

[ -z "$SKIPPED" ] || say "Skipped: $SKIPPED"
[ "$RAN" -gt 0 ] || die "no checks are configured, so nothing was tested (see factory.config.example.env)"
say "TESTS OK ($ID): $RAN check(s) passed"
