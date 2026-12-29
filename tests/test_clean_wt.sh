#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
CLEAN="$ROOT/skills/02-build/clean-wt/scripts/clean_wt.sh"
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
up() { "$SK/wt_up.sh" "$1" demo --worktree-only >/dev/null; }
merged() { printf '[{"number":5,"state":"MERGED","url":"u","headRefOid":"%s"}]' "$1"; }
sha() { git -C "$TMP/a/wt-$1" rev-parse HEAD; }

up 1
out="$("$CLEAN" --dry-run)"
has "no commits: kept" "$out" "KEEP $TMP/a/wt-1 (feat/1-demo): no commits yet"
out="$("$CLEAN" --dry-run 1)"
has "no commits, ID passed: removed" "$out" "REMOVE $TMP/a/wt-1 "

up 2; commit "$TMP/a/wt-2" work
out="$("$CLEAN" --dry-run 2)"
has "unmerged commit: kept" "$out" "not merged into origin/main"
out="$(FAKE_GH_OUT='[{"number":5,"state":"OPEN","url":"u"}]' "$CLEAN" --dry-run 2)"
has "open PR: kept" "$out" "PR #5 still open"

PR_HEAD="$(sha 2)"
out="$(FAKE_GH_OUT="$(merged "$PR_HEAD")" "$CLEAN" --dry-run 2)"
has "HEAD equals merged PR head: removed" "$out" "REMOVE $TMP/a/wt-2 "

commit "$TMP/a/wt-2" later; LATER="$(sha 2)"
out="$(FAKE_GH_OUT="$(merged "$PR_HEAD")" "$CLEAN" --apply 2)"
has "commit after merge: kept" "$out" "commits after merge of PR #5"
eq "commit after merge: branch survives --apply" "$(git rev-parse feat/2-demo)" "$LATER"
ok "commit after merge: worktree survives --apply" test -d "$TMP/a/wt-2"
out="$(FAKE_GH_OUT="$(merged "$LATER")" "$CLEAN" --dry-run 2)"
has "local HEAD behind or at PR head: removed" "$out" "REMOVE $TMP/a/wt-2 "

out="$(FAKE_GH_OUT="$(merged 1111111111111111111111111111111111111111)" "$CLEAN" --dry-run 2)"
has "unknown PR head: kept" "$out" "KEEP $TMP/a/wt-2"

up 3; commit "$TMP/a/wt-3" three
git merge -q --no-ff -m "merge 3" feat/3-demo; git push -q origin main
out="$("$CLEAN" --apply)"
ok "merge commit without a PR: removed" test ! -d "$TMP/a/wt-3"
ok "other worktrees stay" test -d "$TMP/a/wt-1" -a -d "$TMP/a/wt-2"

up 4; commit "$TMP/a/wt-4" four; echo x > "$TMP/a/wt-4/new.txt"
out="$(FAKE_GH_OUT="$(merged "$(sha 4)")" "$CLEAN" --dry-run 4)"
has "uncommitted file: kept" "$out" "uncommitted product changes"
finish
