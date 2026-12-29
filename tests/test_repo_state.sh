#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# Issue 12 in two repositories with the same folder name.
CLEAN="$ROOT/skills/02-build/clean-wt/scripts/clean_wt.sh"; A="$TMP/a/app"; B="$TMP/b/app"
new_repo "$TMP/a"; new_repo "$TMP/b"
upa="$("$SK/wt_up.sh" 12 demo --worktree-only --repo "$A")"; "$SK/wt_up.sh" 12 demo --worktree-only --repo "$B" >/dev/null
SA="$(state_of "$A")"; SB="$(state_of "$B")"
ok "two state folders" test -f "$SA/12/env" -a -f "$SB/12/env" -a "$SA" != "$SB"
has "wt_up prints the env path" "$upa" "wrote $SA/12/env"
eq "wt_env: path for A" "$("$SK/wt_env.sh" 12 --repo "$A")" "$SA/12/env"
eq "wt_env: path from inside B's worktree" "$(cd "$TMP/b/wt-12" && "$SK/wt_env.sh" 12)" "$SB/12/env"
eq "factory wt-env: the same path" "$("$ROOT/scripts/factory" wt-env 12 --repo "$A")" "$SA/12/env"
out="$("$SK/wt_env.sh" 99 --repo "$A" 2>&1)"; eq "wt_env without a worktree: fails" "$?" 1; has "  and says what to do" "$out" "run wt_up.sh 99 first"
eq "ports are unique across repositories" "$(cat "$SA/12/ports" "$SB/12/ports" | cut -d = -f 2 | sort -u | wc -l | tr -d ' ')" 4

# Orphans: only A's own state is removed.
OLD="$XDG_CACHE_HOME/code-factory-wt/12"
for d in "$SA/50" "$SB/60" "$OLD"; do mkdir -p "$d"; echo x > "$d/env"; done
out="$("$CLEAN" --repo "$A" --dry-run)"
has "dry run: A's orphan is listed" "$out" "REMOVE cache $SA/50"
hasnt "dry run: B's state is not mentioned" "$out" "$SB"; hasnt "dry run: the old layout is not mentioned" "$out" "$OLD"
"$CLEAN" --repo "$A" --apply >/dev/null 2>&1
ok "apply: A's orphan is removed" test ! -e "$SA/50"
ok "apply: A's live state stays" test -f "$SA/12/env"
ok "apply: B's state stays" test -f "$SB/12/env" -a -f "$SB/60/env"
ok "apply: the old layout stays" test -f "$OLD/env"
"$SK/wt_down.sh" 12 --purge --repo "$A" >/dev/null
ok "wt_down --purge in A: B's state stays" test ! -e "$SA/12" -a -f "$SB/12/env"

# State from before this layout, for a worktree that still exists in B.
ports="$(cat "$SB/12/ports")"; rm -r "$OLD"; mv "$SB/12" "$OLD"
sed "s#^export WT_LOG_DIR=.*#export WT_LOG_DIR=\"$OLD\"#" "$OLD/env" > "$OLD/env.x"; mv "$OLD/env.x" "$OLD/env"
"$SK/wt_env.sh" 12 --repo "$A" >/dev/null 2>&1; ok "old state of B: A does not take it" test -f "$OLD/env" -a ! -e "$SA/12"
out="$(FACTORY_STACK_DOWN_CMD='echo "stop with port $APP_PORT"' "$SK/wt_down.sh" 12 --repo "$B")"
has "old state of B: wt_down knows the ports" "$out" "stop with port $(printf '%s\n' "$ports" | sed -n 's/^APP_PORT=//p')"
eq "old state of B: moved with the same ports" "$(cat "$SB/12/ports")" "$ports"
ok "old state of B: old folder is gone" test ! -e "$OLD"
eq "old state of B: log folder updated" "$(. "$SB/12/env"; echo "$WT_LOG_DIR")" "$SB/12"
"$SK/wt_up.sh" 12 --worktree-only --repo "$B" >/dev/null; eq "old state of B: wt_up keeps the ports" "$(cat "$SB/12/ports")" "$ports"
mkdir -p "$XDG_CACHE_HOME/code-factory-wt/70"; echo "export WT_DIR=\"$TMP/b/wt-70\"" > "$XDG_CACHE_HOME/code-factory-wt/70/env"
"$SK/wt_env.sh" 70 --repo "$B" >/dev/null 2>&1; ok "old state without a worktree: stays" test -f "$XDG_CACHE_HOME/code-factory-wt/70/env"
hasnt "no skill uses the old path" "$(grep -r 'code-factory-wt}*/<id>' "$ROOT/skills")" "code-factory-wt"
finish
