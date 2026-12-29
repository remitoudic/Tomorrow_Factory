#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# shellcheck source=../scripts/factory_env.sh
. "$ROOT/scripts/factory_env.sh"

run_loader() {
  local cfg="$1"
  env -i PATH="$PATH" HOME="$HOME" FACTORY_CONFIG_FILE="$cfg" \
    bash -c '. "$1"; cd "$2" && factory_load_env; shift 2; for k in "$@"; do printf "%s=%s\n" "$k" "$(printenv "$k" || true)"; done' \
    _ "$ROOT/scripts/factory_env.sh" "$TMP" "${@:2}"
}

cat > "$TMP/comments.env" <<'EOF'
# Leading comment
KEY_DQ="develop" # base
KEY_SQ='staging' # base
KEY_UQ=release # base
KEY_HASH_INSIDE="a # b"
KEY_HASH_BOTH="a # b" # trailing comment
export KEY_EXP="exported" # note
EOF

out="$(run_loader "$TMP/comments.env" KEY_DQ KEY_SQ KEY_UQ KEY_HASH_INSIDE KEY_HASH_BOTH KEY_EXP)"
has "double-quoted inline comment stripped" "$out" "KEY_DQ=develop"
has "single-quoted inline comment stripped" "$out" "KEY_SQ=staging"
has "unquoted inline comment stripped" "$out" "KEY_UQ=release"
has "hash inside quotes preserved" "$out" "KEY_HASH_INSIDE=a # b"
has "hash inside quotes preserved with trailing comment" "$out" "KEY_HASH_BOTH=a # b"
has "export prefix with inline comment stripped" "$out" "KEY_EXP=exported"

# Exported env override beats config file
override_out="$(
  env -i PATH="$PATH" HOME="$HOME" FACTORY_CONFIG_FILE="$TMP/comments.env" KEY_DQ="override" \
    bash -c '. "$1"; cd "$2" && factory_load_env; printf "KEY_DQ=%s\n" "$KEY_DQ"' \
    _ "$ROOT/scripts/factory_env.sh" "$TMP"
)"
eq "exported override preserved" "$override_out" "KEY_DQ=override"

# Invalid names warn with line numbers and never execute command substitutions
cat > "$TMP/invalid.env" <<EOF
GOOD_ONE=ok
1BAD=nope
BAD-NAME=nope
FOO\$(touch "$TMP/pwned")=bar
GOOD_TWO=still_ok
EOF
warn_out="$(
  env -i PATH="$PATH" HOME="$HOME" FACTORY_CONFIG_FILE="$TMP/invalid.env" \
    bash -c '. "$1"; cd "$2" && factory_load_env; printf "G1=%s G2=%s\n" "$GOOD_ONE" "$GOOD_TWO"' \
    _ "$ROOT/scripts/factory_env.sh" "$TMP" 2>&1
)"
has "invalid line 2 warns" "$warn_out" "invalid.env:2:"
has "invalid line 3 warns" "$warn_out" "invalid.env:3:"
has "invalid line 4 warns" "$warn_out" "invalid.env:4:"
has "valid lines still load" "$warn_out" "G1=ok G2=still_ok"
ok "command substitution in invalid key did not run" test ! -e "$TMP/pwned"

# Every value in factory.config.example.env loads unchanged
ex_keys="$(sed -nE 's/^(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=.*/\2/p' "$ROOT/factory.config.example.env")"
ex_out="$(
  # shellcheck disable=SC2086
  run_loader "$ROOT/factory.config.example.env" $ex_keys
)"
eq "example FACTORY_REPO_SLUG" "$(printf '%s\n' "$ex_out" | sed -n 's/^FACTORY_REPO_SLUG=//p')" "owner/repo"
eq "example FACTORY_DEFAULT_BRANCH" "$(printf '%s\n' "$ex_out" | sed -n 's/^FACTORY_DEFAULT_BRANCH=//p')" "main"
eq "example FACTORY_E2E_CMD" "$(printf '%s\n' "$ex_out" | sed -n 's/^FACTORY_E2E_CMD=//p')" "npx playwright test --reporter=line,json"
eq "example FACTORY_CI_WAIT_SECONDS" "$(printf '%s\n' "$ex_out" | sed -n 's/^FACTORY_CI_WAIT_SECONDS=//p')" "30"

# Integration: temporary repo with commented default branch
new_repo "$TMP/r"
echo 'FACTORY_DEFAULT_BRANCH="main" # base' > "$TMP/r/app/factory.config.env"
up_out="$("$SK/wt_up.sh" 1 comment-branch --worktree-only --repo "$TMP/r/app" 2>&1)"
ok "wt_up created worktree from commented default branch" test -d "$TMP/r/wt-1"
has "wt_up ready" "$up_out" "READY"
state_out="$("$SK/wt_state.sh" 1 --repo "$TMP/r/app" 2>&1)"
has "wt_state commits line uses origin/main" "$state_out" "ahead of origin/main"
hasnt "wt_state has no comment or quotes" "$state_out" "# base"


# The state folder of a repository.
new_repo "$TMP/one"; new_repo "$TMP/two"; mkdir "$TMP/one/app/sub"
git -C "$TMP/one/app" worktree add -q -b wt "$TMP/one/wt-1"
key() { (. "$ROOT/scripts/factory_env.sh"; factory_load_env "$1"; printf '%s' "$FACTORY_REPO_STATE"); }
one="$(key "$TMP/one/app")"
ok "same folder name elsewhere: another state folder" test "$one" != "$(key "$TMP/two/app")"
eq "state folder starts with the repository name" "${one%-*}" "$XDG_CACHE_HOME/code-factory-wt/app"
eq "worktree: same state folder" "$(key "$TMP/one/wt-1")" "$one"
eq "subfolder: same state folder" "$(key "$TMP/one/app/sub")" "$one"
eq "another FACTORY_STATE_ROOT is used" "$(FACTORY_STATE_ROOT="$TMP/s" key "$TMP/one/app")" "$TMP/s/$(basename "$one")"
mv "$TMP/two/app" "$TMP/two/.my app"
eq "special characters in the name are replaced" "$(basename "$(key "$TMP/two/.my app")" | sed 's/-[0-9]*$//')" "-my-app"
mkdir "$TMP/alone"; cp -R "$ROOT/skills" "$TMP/alone/"
eq "skills without factory_env.sh: same state folder" "$(. "$TMP/alone/skills/04-ship/issue-solving/scripts/wt_lib.sh"; wt_init "$TMP/two/.my app"; echo "$STATE_ROOT")" "$(key "$TMP/two/.my app")"
finish
