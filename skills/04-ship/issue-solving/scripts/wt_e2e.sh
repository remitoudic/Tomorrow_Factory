#!/usr/bin/env bash
# Run E2E tests in an issue worktree, restore unrelated docs/testing diffs,
# and classify failures into KNOWN vs NEW via check_failures.py.
# Passes only on results written by this run, so FACTORY_E2E_CMD must enable
# Playwright's JSON reporter (--reporter=line,json).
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
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_e2e.sh <issue-id> [--spec <spec-name>] [--mobile]"
check_id "$ID"

wt_init "$REPO_ARG"

WT="$(wt_dir "$ID")"
[ -d "$WT" ] || die "worktree not found: $WT"
SD="$(state_dir "$ID")"
mkdir -p "$SD/e2e"
use_worktree_env "$ID"

JSON_OUT="$SD/e2e/results.json"
E2E_CMD="${FACTORY_E2E_CMD:-npx playwright test --reporter=line,json}"
[ "$MOBILE" = 1 ] && export FACTORY_E2E_MOBILE=1

cd "$WT"
rm -f "$JSON_OUT"
set +e
PLAYWRIGHT_JSON_OUTPUT_NAME="$JSON_OUT" eval "$E2E_CMD $SPECS"
E2E_RC=$?
set -e

restore_other_testing_files "$WT" "$ID"

if [ ! -s "$JSON_OUT" ]; then
  warn "no E2E results were written (command exit code $E2E_RC): $E2E_CMD"
  warn "if the tests did run, enable the JSON reporter in FACTORY_E2E_CMD, e.g. --reporter=line,json"
  [ "$E2E_RC" != 0 ] || E2E_RC=1
  exit "$E2E_RC"
fi

/usr/bin/python3 "$WT_SCRIPTS_DIR/check_failures.py" --command-status "$E2E_RC" "$JSON_OUT"
