#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
A="$TMP/a/app"; B="$TMP/b/app"
new_repo "$TMP/a"; new_repo "$TMP/b"
git -C "$B" checkout -q -b develop; commit "$B" dev; git -C "$B" push -q origin develop
echo 'FACTORY_DEFAULT_BRANCH="main"' > "$A/factory.config.env"
printf 'FACTORY_DEFAULT_BRANCH="develop"\nFACTORY_LINT_CMD="pwd"\nFACTORY_E2E_CMD="pwd; false"\n' > "$B/factory.config.env"
cd "$A" || exit 1

out="$("$SK/wt_state.sh" 1 --repo "$B")"
has "wt_state: uses B" "$out" "repo:      $B"
has "wt_state: uses B's config" "$out" "ahead of origin/develop"
out="$("$SK/wt_state.sh" 1)"
has "wt_state: current directory without --repo" "$out" "repo:      $A"
out="$(FACTORY_DEFAULT_BRANCH=main "$SK/wt_state.sh" 1 --repo "$B")"
has "exported setting beats the config file" "$out" "ahead of origin/main"
out="$(FACTORY_MAIN_REPO="$A" "$SK/wt_state.sh" 1 --repo "$B")"
has "--repo beats an inherited FACTORY_MAIN_REPO" "$out" "repo:      $B"

"$SK/wt_up.sh" 1 demo --worktree-only --repo "$B" >/dev/null
ok "wt_up: worktree next to B" test -d "$TMP/b/wt-1"
ok "wt_up: nothing next to A" test ! -e "$TMP/a/wt-1"
ok "wt_up: based on B's develop" test -f "$TMP/b/wt-1/dev.txt"
has "wt_test: runs in B's worktree" "$("$SK/wt_test.sh" 1 --lint --repo "$B")" "$TMP/b/wt-1"
has "wt_e2e: runs in B's worktree" "$("$SK/wt_e2e.sh" 1 --repo "$B" 2>&1)" "$TMP/b/wt-1"
has "wt_preflight: finds B's worktree" "$("$SK/wt_preflight.sh" 1 --repo "$B" 2>&1)" "FAIL: no feature spec"
has "wt_down: succeeds for B" "$("$SK/wt_down.sh" 1 --repo "$B")" "DOWN 1"
has "clean_wt: uses B" "$("$ROOT/skills/02-build/clean-wt/scripts/clean_wt.sh" --repo "$B")" "repo: $B "

SHIP="$ROOT/skills/04-ship/issue-shipping/scripts/ship_pr.sh"
git -C "$A" branch feat/1-in-a
printf '#!/bin/bash\necho "$PWD $*" >> "%s/gh.log"\n' "$TMP" > "$TMP/bin/gh"
out="$("$SHIP" 1 --repo "$B" --dry-run 2>&1)"
has "ship_pr: finds B's branch" "$out" "no open PR for feat/1-demo"
has "ship_pr: queries GitHub from B" "$(cat "$TMP/gh.log")" "$B pr list --head feat/1-demo"
hasnt "ship_pr: never queries from A" "$(cat "$TMP/gh.log")" "$A "

for s in wt_state wt_up wt_down wt_test wt_e2e wt_preflight; do
  out="$("$SK/$s.sh" 1 --repo "$TMP/missing" 2>&1)"; rc=$?
  has "$s: missing repo is an error" "rc=$rc $out" "repo directory not found"
  ok "$s: missing repo exits non-zero" test "$rc" != 0
done
finish
