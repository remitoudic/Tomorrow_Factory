#!/usr/bin/env bash
# Run E2E tests in an issue worktree, restore unrelated docs/testing diffs,
# and classify failures into KNOWN vs NEW via check_failures.py.
#
#   wt_e2e.sh <issue-id> [--spec <spec-name>] [--mobile] [--repo <path>]
#
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" SPECS="" MOBILE=0 REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --spec) shift; SPECS="${SPECS}${SPECS:+ }${1:?--spec requires a file}" ;;
    --mobile) MOBILE=1 ;;
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_e2e.sh <issue-id> [--spec <spec-name>] [--mobile]"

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
mkdir -p "$SD/e2e"
[ -f "$SD/env" ] && . "$SD/env"

JSON_OUT="$SD/e2e/results.json"
E2E_CMD="${FACTORY_E2E_CMD:-npx playwright test}"
[ "$MOBILE" = 1 ] && export FACTORY_E2E_MOBILE=1

cd "$WT"
set +e
PLAYWRIGHT_JSON_OUTPUT_NAME="$JSON_OUT" eval "$E2E_CMD $SPECS"
E2E_RC=$?
set -e

restore_other_testing_files "$WT" "$ID"

if [ -f "$JSON_OUT" ]; then
  /usr/bin/python3 "$WT_SCRIPTS_DIR/check_failures.py" "$JSON_OUT"
  exit $?
fi

exit "$E2E_RC"
