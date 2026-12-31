#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
CLEAN="$ROOT/skills/02-build/clean-wt/scripts/clean_wt.sh"
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
up() { "$SK/wt_up.sh" "$1" demo --worktree-only >/dev/null; }
# merged <head> [<base>]: the answer of gh for one merged PR.
merged() { printf '[{"number":5,"state":"MERGED","url":"u","headRefOid":"%s","baseRefName":"%s"}]' "$1" "${2:-main}"; }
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

# A tracked file in an artefact folder is work, not an artefact.
mkdir reports; echo a > reports/r.txt; git add -A; git commit -qm reports; git push -q origin main
up 5; commit "$TMP/a/wt-5" five; echo edited >> "$TMP/a/wt-5/reports/r.txt"
out="$(FAKE_GH_OUT="$(merged "$(sha 5)")" "$CLEAN" --apply 5)"
has "tracked file in reports/ edited: kept" "$out" "KEEP $TMP/a/wt-5 (feat/5-demo): uncommitted product changes"
eq "tracked file in reports/ edited: edit survives" "$(tail -1 "$TMP/a/wt-5/reports/r.txt")" edited
git -C "$TMP/a/wt-5" checkout -q reports/r.txt; git -C "$TMP/a/wt-5" mv five.txt reports/five.txt
out="$(FAKE_GH_OUT="$(merged "$(sha 5)")" "$CLEAN" --dry-run 5)"
has "tracked file moved into reports/: kept" "$out" "uncommitted product changes"
git -C "$TMP/a/wt-5" reset -q --hard; echo x > "$TMP/a/wt-5/reports/new report.txt"; echo x > "$TMP/a/wt-5/run.log"
out="$(FAKE_GH_OUT="$(merged "$(sha 5)")" "$CLEAN" --apply 5)"; rc=$?
eq "only untracked artefacts: succeeds" "$rc" 0
ok "only untracked artefacts: removed" test ! -d "$TMP/a/wt-5"
ok "only untracked artefacts: branch deleted" test -z "$(git branch --list feat/5-demo)"

up 6; commit "$TMP/a/wt-6" six; git -C "$TMP/a/wt-6" config status.showUntrackedFiles no; echo x > "$TMP/a/wt-6/new.py"
out="$(FAKE_GH_OUT="$(merged "$(sha 6)")" "$CLEAN" --dry-run 6)"
git config --unset status.showUntrackedFiles
has "untracked files hidden by git settings: kept" "$out" "uncommitted product changes"
rm "$TMP/a/wt-6/new.py"
out="$(FAKE_GH_OUT="$(merged "$(sha 6)" develop)" "$CLEAN" --apply 6)"
has "PR merged into develop: kept" "$out" "KEEP $TMP/a/wt-6 (feat/6-demo): not merged into origin/main"
ok "PR merged into develop: worktree and branch survive" test -d "$TMP/a/wt-6" -a -n "$(git branch --list feat/6-demo)"
out="$(FAKE_GH_OUT="$(merged 1111111111111111111111111111111111111111 | tr -d ']'),$(merged "$(sha 6)" | tr -d '[')" "$CLEAN" --dry-run 6)"
has "several merged PRs: the one with this commit counts" "$out" "REMOVE $TMP/a/wt-6 "

# A new worktree on the branch name of an older, squash-merged PR.
git checkout -q -b old; commit . old; OLD="$(git rev-parse HEAD)"; git checkout -q main; git push -q origin main
up 7
out="$(FAKE_GH_OUT="$(merged "$OLD")" "$CLEAN" --apply)"
has "reused branch name: kept" "$out" "KEEP $TMP/a/wt-7 (feat/7-demo): no commits yet"
ok "reused branch name: worktree survives" test -d "$TMP/a/wt-7"
out="$(FAKE_GH_OUT="$(merged "$OLD")" "$CLEAN" --dry-run 7)"
has "reused branch name, ID passed: removed" "$out" "REMOVE $TMP/a/wt-7 "
out="$(FAKE_GH_OUT="$(merged "$(sha 7)")" "$CLEAN" --dry-run)"
has "reused branch name after a fast-forward merge: kept" "$out" "KEEP $TMP/a/wt-7 (feat/7-demo): no commits yet"

# The shared stack runs from the worktree that is removed.
up 8; commit "$TMP/a/wt-8" eight
printf '#!/bin/bash\necho "%s"\n' "$TMP/a/wt-8" > "$TMP/bin/docker"; chmod +x "$TMP/bin/docker"
out="$(FAKE_GH_OUT="$(merged "$(sha 8)")" FACTORY_COMPOSE_PROJECT=shared FACTORY_STACK_UP_CMD="ls -d '$TMP/a/wt-8'; pwd" "$CLEAN" --apply 8)"
has "shared stack: rebuilt from the main checkout before the removal" "$out" "$TMP/a/wt-8
$TMP/a/app
rebuilt shared stack from $TMP/a/app
removed worktree $TMP/a/wt-8"
# A stack command and a stop script that read their input, like docker compose exec.
up 8; commit "$TMP/a/wt-8" eight; up 9; commit "$TMP/a/wt-9" nine
git merge -q --no-edit feat/8-demo feat/9-demo >/dev/null; git push -q origin main
printf '#!/bin/bash\ncat >/dev/null\n' > "$TMP/reads.sh"; chmod +x "$TMP/reads.sh"
out="$(FACTORY_COMPOSE_PROJECT=shared FACTORY_STACK_UP_CMD="cat >/dev/null" FACTORY_WT_DOWN_SCRIPT="$TMP/reads.sh" "$CLEAN" --apply 8 9 2>&1)"
has "commands that read input: first worktree removed" "$out" "removed worktree $TMP/a/wt-8"
has "commands that read input: second worktree removed too" "$out" "removed worktree $TMP/a/wt-9"
rm "$TMP/bin/docker"

# The stop script leaves a file or a commit behind after the first check.
# It calls the real wt_down.sh first, like a configured project.
down() { printf '#!/bin/bash\n"%s" "$@" >/dev/null\n%s\n' "$SK/wt_down.sh" "$1" > "$TMP/down.sh"; chmod +x "$TMP/down.sh"; }
export FACTORY_WT_DOWN_SCRIPT="$TMP/down.sh" FACTORY_STACK_DOWN_CMD="touch '$TMP/stopped'"
STATE="$(state_of "$PWD")/6"; mkdir -p "$STATE"
apply6() { rm -f "$TMP/stopped"; out="$(FAKE_GH_OUT="$(merged "$(sha 6)")" "$CLEAN" --apply 6 2>&1)"; rc=$?; }
kept6() { test -d "$TMP/a/wt-6" -a -n "$(git branch --list feat/6-demo)" -a -d "$STATE"; }
down "echo x > '$TMP/a/wt-6/late.py'"; apply6
eq "file appears after the check: exit code 1" "$rc" 1
has "file appears after the check: explained" "$out" "KEEP $TMP/a/wt-6: it changed while its stack was being stopped"
ok "file appears after the check: file, branch, and state survive" test -f "$TMP/a/wt-6/late.py"; ok "  and nothing is deleted" kept6
rm "$TMP/a/wt-6/late.py"
down "cd '$TMP/a/wt-6' && echo x > c.txt && git add -A && git commit -qm late"; apply6
ok "commit appears after the check: worktree and branch survive" test -f "$TMP/a/wt-6/c.txt" -a "$(git rev-parse feat/6-demo)" = "$(sha 6)"
down "exit 3"; apply6
eq "stack cannot be stopped: exit code 1" "$rc" 1
has "stack cannot be stopped: explained" "$out" "KEEP $TMP/a/wt-6: its stack could not be stopped"
ok "stack cannot be stopped: worktree, branch, and state survive" kept6
down ""
git worktree lock "$TMP/a/wt-6"; apply6; git worktree unlock "$TMP/a/wt-6"
has "locked: kept" "$out" "KEEP $TMP/a/wt-6 (feat/6-demo): the worktree is locked"
ok "locked: worktree, branch, and state survive" kept6
ok "locked: stack is not stopped" test ! -e "$TMP/stopped"
mkdir -p "$TMP/a/wt-6/reports"; new_repo "$TMP/a/wt-6/reports/nested"; rm -rf "$TMP/a/wt-6/reports/nested/origin.git"; apply6
has "another git repository in reports/: kept" "$out" "uncommitted product changes"
echo 'reports/' >> "$(git rev-parse --git-common-dir)/info/exclude"; apply6
has "another git repository in an ignored folder: kept" "$out" "uncommitted product changes"
ok "another git repository in an ignored folder: survives" test -d "$TMP/a/wt-6/reports/nested"
mkdir -p "$TMP/a/wt-6/node_modules"; mv "$TMP/a/wt-6/reports/nested" "$TMP/a/wt-6/node_modules/"
echo 'node_modules/' >> "$(git rev-parse --git-common-dir)/info/exclude"
hasnt "another git repository in node_modules: not in the way" "$(FAKE_GH_OUT="$(merged "$(sha 6)")" "$CLEAN" --dry-run 6)" "KEEP"
rm -rf "$TMP/a/wt-6/node_modules"
git -C "$TMP/a/wt-6" update-index --add --cacheinfo "160000,$(sha 6),lib"; mkdir "$TMP/a/wt-6/lib"; git -C "$TMP/a/wt-6" commit -qm submodule; apply6
has "submodule: kept" "$out" "it contains git submodules"
ok "submodule: stack is not stopped" test ! -e "$TMP/stopped"
git -C "$TMP/a/wt-6" rm -q --cached lib; git -C "$TMP/a/wt-6" commit -qm "no submodule"; apply6
eq "nothing in the way: succeeds" "$rc" 0
ok "nothing in the way: stack stopped, worktree and state removed" test -e "$TMP/stopped" -a ! -e "$TMP/a/wt-6" -a ! -e "$STATE"

# The same in a folder with spaces.
unset FACTORY_WT_DOWN_SCRIPT FACTORY_STACK_DOWN_CMD
Q="$TMP/my  projects"; new_repo "$Q"; mv "$Q/app" "$Q/my app"; cd "$Q/my app" || exit 1
for i in 1 2; do up $i; commit "$Q/wt-$i" "work$i"; done
git merge -q --no-ff --no-edit feat/1-demo >/dev/null; git push -q origin main
out="$("$CLEAN" --dry-run)"
has "path with spaces: merged worktree listed" "$out" "REMOVE $Q/wt-1 "
has "path with spaces: unmerged worktree kept" "$out" "KEEP $Q/wt-2 (feat/2-demo): not merged"
hasnt "path with spaces: main checkout not listed" "$out" "KEEP $Q/my app"
hasnt "path with spaces: main checkout not removed" "$out" "REMOVE $Q/my app"
out="$("$CLEAN" --apply)"
ok "path with spaces: worktree removed" test ! -e "$Q/wt-1"
eq "path with spaces: branch removed" "$(git branch --list feat/1-demo)" ""
ok "path with spaces: main checkout and the other worktree stay" test -f "$Q/my app/init.txt" -a -f "$Q/wt-2/work2.txt"
# A branch without commits in a project with a history that is longer than the buffer of a pipe.
new_repo "$TMP/long"; cd "$TMP/long/app" || exit 1
{ for i in $(seq 1 3000); do
    printf 'commit refs/heads/long\ncommitter t <t@example.com> %s +0000\ndata 1\nx\n' "$((1700000000 + i))"
    [ "$i" != 1 ] || echo "from refs/heads/main^0"
  done; } | git fast-import --quiet
git merge -q --ff-only long; git push -q origin main; git branch -q -D long
"$SK/wt_up.sh" 1 demo --worktree-only >/dev/null; out="$("$CLEAN" --dry-run)"
has "long history, no commits: kept" "$out" "KEEP $TMP/long/wt-1 (feat/1-demo): no commits yet"
finish
