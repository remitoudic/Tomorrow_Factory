#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# A copy of the factory, so that a test can delete a skill from it.
R="$TMP/factory"; mkdir "$R"
cp -R "$ROOT/skills" "$ROOT/scripts" "$ROOT/sync_skills.sh" "$ROOT/.sync-aliases" "$ROOT/.sync-ignore" "$R/"
CL="$HOME/.claude/skills"; CMD="$HOME/.config/opencode/commands"; GEM="$HOME/.gemini/config/skills"
run() { out="$("$R/sync_skills.sh" "$@" 2>&1)"; rc=$?; }
commands() { ls "$CMD"/*.md | wc -l | tr -d ' '; }

run; eq "first sync: succeeds" "$rc" 0
run --check; eq "check after the sync: succeeds" "$rc" 0
ok "no Antigravity folder is created" test ! -e "$HOME/.gemini/antigravity"
hasnt "README does not name the Antigravity folder" "$(cat "$ROOT/README.md")" ".gemini/antigravity/skills"

# Links that the user made.
mkdir -p "$GEM/my-own" "$TMP/mine/issues" "$HOME/.gemini/antigravity"
ln -s "$GEM/my-own" "$CL/my-own"; ln -s "$TMP/unplugged/skill" "$CL/unplugged"; ln -s "$TMP/mine" "$HOME/.gemini/antigravity/skills"
run; eq "foreign links: sync succeeds" "$rc" 0
eq "link into the Gemini folder: kept" "$(readlink "$CL/my-own")" "$GEM/my-own"
eq "link with a missing target: kept" "$(readlink "$CL/unplugged")" "$TMP/unplugged/skill"
ln -sfn "$TMP/mine/issues" "$CL/issues"; ln -sfn "$TMP/unplugged/clean_wt" "$CL/clean_wt"
for mode in "" --dry-run --check; do
  run $mode; eq "same-named links, '$mode': exit code 1" "$rc" 1
  has "same-named link, '$mode': reported" "$out" "CONFLICT (claude): kept your link $CL/issues -> $TMP/mine/issues"
  has "same-named alias with a missing target, '$mode': reported" "$out" "CONFLICT (claude): kept your link $CL/clean_wt"
  eq "same-named link, '$mode': kept" "$(readlink "$CL/issues") $(readlink "$CL/clean_wt")" "$TMP/mine/issues $TMP/unplugged/clean_wt"
done
run --replace-links --dry-run; has "--replace-links --dry-run: announced" "$out" "WOULD UPDATE (claude): $CL/issues"
eq "--replace-links --dry-run: link kept" "$(readlink "$CL/issues")" "$TMP/mine/issues"
run --replace-links; eq "--replace-links: succeeds" "$rc" 0
eq "--replace-links: link switched" "$(readlink "$CL/issues")" "$R/skills/01-intake/issues"
ok "--replace-links: the old target is untouched" test -d "$TMP/mine/issues"
eq "--replace-links: other foreign links stay" "$(readlink "$CL/unplugged")" "$TMP/unplugged/skill"

# OpenCode commands.
n="$(commands)"; run --stage 01-intake
eq "--stage: succeeds" "$rc" 0; eq "--stage: all commands stay" "$(commands)" "$n"
run --check; eq "check after --stage: succeeds" "$rc" 0
rm "$CMD/issues.md"; run --check
eq "missing command: check fails" "$rc" 1
has "missing command: named" "$out" "MISSING (opencode-commands): $CMD/issues.md"
has "missing command: summary is printed" "$out" "CHECK FAILED: 1 issue(s) found"
echo "my own command" > "$CMD/issues.md"; run
has "own command with the same name: reported" "$out" "CONFLICT (opencode-commands): kept your own $CMD/issues.md"
eq "own command with the same name: kept" "$(cat "$CMD/issues.md")" "my own command"
rm "$CMD/issues.md"; run; eq "after the conflict: succeeds" "$rc" 0
echo "changed description" >> "$CMD/issues.md"; run; hasnt "generated command: updated" "$(cat "$CMD/issues.md")" "changed description"

# Links that only seem to point into skills/.
mkdir "$R/outside"; ln -sfn "$R/skills/../outside" "$CL/issues"; ln -s "$R/skills/../outside" "$CL/notes"; run
has "link through skills/..: reported" "$out" "CONFLICT (claude): kept your link $CL/issues"
eq "link through skills/..: kept" "$(readlink "$CL/issues") $(readlink "$CL/notes")" "$R/skills/../outside $R/skills/../outside"
rm "$CL/issues" "$CL/notes"; run

# The same factory through a symlink, and after it was moved.
ln -s "$R" "$TMP/alias"; out="$("$TMP/alias/sync_skills.sh" 2>&1)"; eq "factory called through a symlink: succeeds" "$?" 0
hasnt "factory called through a symlink: changes nothing" "$out" "UPDATED"
ln -sfn "$TMP/alias/skills/01-intake/issues" "$CL/issues"; run; eq "link written through a symlink: succeeds" "$rc" 0
eq "link written through a symlink: rewritten" "$(readlink "$CL/issues")" "$R/skills/01-intake/issues"
mkdir "$R/skills/02-build/old-skill"; echo x > "$R/skills/02-build/old-skill/SKILL.md"; run
mv "$R" "$TMP/moved"; R="$TMP/moved"; rm -r "$R/skills/02-build/old-skill"
run --dry-run; has "moved factory, --dry-run: announced" "$out" "WOULD UPDATE (claude): $CL/issues"
run
eq "moved factory: succeeds" "$rc" 0; hasnt "moved factory: no conflicts" "$out" "CONFLICT"
eq "moved factory: links repaired" "$(readlink "$CL/issues") $(readlink "$HOME/.local/bin/factory")" "$R/skills/01-intake/issues $R/scripts/factory"
ok "moved factory: link of a deleted skill removed" test ! -L "$CL/old-skill"
rm "$CL/issues"; ln -s "$TMP/unplugged/skills/01-mine/issues" "$CL/issues"; run
has "missing target with a similar path: reported" "$out" "CONFLICT (claude): kept your link $CL/issues"
rm "$CL/issues"; run
eq "moved factory: foreign link kept" "$(readlink "$CL/unplugged")" "$TMP/unplugged/skill"

# A skill that is ignored later.
cp "$R/.sync-ignore" "$TMP/ignore"; echo '*:github-issue-creator' >> "$R/.sync-ignore"; run
ok "ignored skill: link and command removed" test ! -L "$CL/github-issue-creator" -a ! -e "$CMD/github-issue-creator.md"
run --check; eq "ignored skill: check succeeds" "$rc" 0
cp "$TMP/ignore" "$R/.sync-ignore"; run

# A skill that is deleted from the factory. --stage must not hide it.
rm -r "$R/skills/02-build/issue-implementation"; run --stage 01-intake
ok "deleted skill: link removed" test ! -L "$CL/issue-implementation"
ok "deleted skill: command removed" test ! -e "$CMD/issue-implementation.md"
ok "deleted skill: other commands stay" test -f "$CMD/clean-wt.md"
run --check; eq "check after the deletion: succeeds" "$rc" 0
finish
