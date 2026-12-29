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

# Every path inside B leads to the main checkout of B and its settings. The config
# is not tracked, so the worktree made by hand has no copy of it.
git -C "$B" worktree add -q -b feat/9-hand "$TMP/b/wt-9" develop
mkdir -p "$B/sub/dir"; ln -s "$TMP/b" "$TMP/link"
settings() { bash -c '. "$0/wt_lib.sh"; wt_init "$1"; echo "$MAIN $FACTORY_DEFAULT_BRANCH $PARENT $(compose_project 9)"' "$SK" "$1" 2>&1; }
want="$(settings "$B")"
has "main checkout: its own settings" "$want" "$B develop $TMP/b wt-app-"
for path in "$TMP/b/wt-9" "$B/sub/dir" "$TMP/link/app" "$TMP/link/wt-9" ../../b/app "$B/.git/.."; do
  eq "--repo ${path#"$TMP/"}: same settings" "$(settings "$path")" "$want"
done
eq "started in a symlinked worktree without --repo: same settings" "$(cd "$TMP/link/wt-9" && settings "")" "$want"
eq "inherited FACTORY_MAIN_REPO is a worktree: same settings" "$(FACTORY_MAIN_REPO="$TMP/b/wt-9" settings "")" "$want"
out="$(FACTORY_CONFIG_FILE="$A/factory.config.env" settings "$B")"
has "inherited FACTORY_CONFIG_FILE: ignored" "$out" "$want"
has "inherited FACTORY_CONFIG_FILE: warning" "$out" "WARN: ignoring FACTORY_CONFIG_FILE"
has "FACTORY_CONFIG_FILE without --repo: used" "$(FACTORY_CONFIG_FILE="$B/factory.config.env" settings "")" "$A develop"
mkdir "$TMP/plain"; out="$(settings "$TMP/plain")"
eq "folder outside git: error" "$out" "ERROR: not inside a git repository: $TMP/plain"

"$SK/wt_up.sh" 2 demo --worktree-only >/dev/null
after_a() { ( . "$XDG_CACHE_HOME/code-factory-wt/2/env"; "$@" ); }
has "env file of A: names A's branch for the skills" "$(after_a env)" "FACTORY_DEFAULT_BRANCH=main"
eq "env file of A sourced, then --repo B: B's settings" "$(after_a settings "$B")" "$want"
has "env file of A sourced, then A: A's settings" "$(after_a settings "$A")" "$A main"

# The base branch gate of ship_pr.sh with the path of a worktree.
printf '#!/bin/bash\ncase "$*" in *"--state open"*) echo 5 ;; *baseRefName*) echo main ;; *) echo x ;; esac\n' > "$TMP/bin/gh"
has "ship_pr --repo <worktree>: base branch gate works" "$("$SHIP" 9 --repo "$TMP/b/wt-9" --dry-run 2>&1)" "FAIL  PR: base is not develop"

# The same without factory_env.sh, for skills that were copied on their own.
mkdir "$TMP/alone"; cp -R "$ROOT/skills" "$TMP/alone/"
(SK="$TMP/alone/skills/04-ship/issue-solving/scripts"; for path in "$B" "$TMP/link/wt-9" "$B/sub/dir"; do settings "$path"; done) > "$TMP/fallback"
eq "without factory_env.sh: one main checkout" "$(cut -d ' ' -f 1 "$TMP/fallback" | sort -u)" "$B"
for s in 02-build/clean-wt/scripts/clean_wt 03-verify/run-e2e-local/scripts/e2e_worktree; do
  has "without factory_env.sh: ${s##*/} rejects a folder outside git" "$("$TMP/alone/skills/$s.sh" --repo "$TMP/plain" 2>&1)" "not inside a git repository"
done
finish
