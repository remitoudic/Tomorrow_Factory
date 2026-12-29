#!/usr/bin/env bash
# Print the path of a worktree's env file, which wt_up.sh writes.
#
#   source "$(wt_env.sh <issue-id> [--repo <path>])"
#
# Compatible with macOS bash 3.2.
set -euo pipefail
. "$(dirname "$0")/wt_lib.sh"

ID="" REPO_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) shift; REPO_ARG="${1:?--repo requires a path}" ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    -*) die "unknown flag $1" ;;
    *) ID="$1" ;;
  esac
  shift
done
[ -n "$ID" ] || die "usage: wt_env.sh <issue-id> [--repo <path>]"
check_id "$ID"

wt_init "$REPO_ARG"
ENV_FILE="$(state_dir "$ID")/env"
[ -f "$ENV_FILE" ] || die "no env file for $ID in $MAIN; run wt_up.sh $ID first"
printf '%s\n' "$ENV_FILE"
