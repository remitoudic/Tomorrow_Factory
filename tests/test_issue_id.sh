#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# Invalid issue IDs must not reach folders outside the worktree's own state.
SHIP="$ROOT/skills/04-ship/issue-shipping/scripts/ship_pr.sh"; A="$TMP/a/app"; B="$TMP/b/app"
check() { ( . "$SK/wt_lib.sh"; check_id "$1" ) 2>&1; }
for id in 12 12b e2e 1.2_x-y; do out="$(check "$id")"; eq "accepted: $id" "$? $out" "0 "; done
for id in "" . .. .x _x a/b ../x /x "1 2" $'12\n13' '1*' '1$x'; do
  out="$(check "$id")"; eq "rejected: '$id'" "$?" 1; has "  with a message" "$out" "invalid issue id: '$id'"
done

new_repo "$TMP/a"; new_repo "$TMP/b"
for r in "$A" "$B"; do "$SK/wt_up.sh" 12 demo --worktree-only --repo "$r" >/dev/null; done
other="../$(basename "$(state_of "$B")")/12"
snapshot() { (cd "$TMP" && find a b cache -not -path '*/.git/*' -not -path '*/origin.git/*' | sort; cat "$(state_of "$B")/12/env"; git -C "$A" worktree list; git -C "$A" branch); }
before="$(snapshot)"
for id in "$other" a/b ..; do
  for s in "$SK/wt_up.sh" "$SK/wt_down.sh" "$SK/wt_env.sh" "$SK/wt_e2e.sh" "$SK/wt_test.sh" "$SK/wt_state.sh" "$SK/wt_preflight.sh" "$SHIP"; do
    case "$s" in */wt_up.sh) opt=--worktree-only ;; */wt_down.sh) opt=--purge ;; *) opt="" ;; esac
    out="$("$s" "$id" ${opt:+"$opt"} --repo "$A" 2>&1)"; rc=$?; eq "$(basename "$s") $id: fails" "$rc" 1
    has "  because of the id" "$out" "invalid issue id: '$id'"
  done
done
eq "nothing changed in both repositories" "$(snapshot)" "$before"

"$SK/wt_up.sh" e2e demo --worktree-only --repo "$A" >/dev/null; ok "wt_up e2e: works" test -f "$(state_of "$A")/e2e/env"
"$SK/wt_down.sh" e2e --purge --repo "$A" >/dev/null; ok "wt_down e2e --purge: works" test ! -e "$(state_of "$A")/e2e"
finish
