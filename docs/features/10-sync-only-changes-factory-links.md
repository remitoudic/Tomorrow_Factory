---
title: Stop skill sync changing links it did not create
type: bug
---

## 1. Problem

### What is wrong

`sync_skills.sh` can remove or replace skills that do not belong to the factory. In a temporary home folder:

- A user's own link in `~/.claude/skills` pointing to `~/.gemini/config/skills/my-own` was removed.
- A link to a skill on a disconnected drive was removed.
- `--stage 01-intake` deleted 10 OpenCode commands belonging to other stages, while their skills stayed installed.
- `--check` stopped at missing OpenCode commands without printing its `CHECK FAILED` summary.

From reading the code: a link with the same name as a factory skill, but pointing elsewhere, is replaced without a warning. The README also says skills are installed to `~/.gemini/antigravity/skills`, but the script only checks that link and never creates it.

### What changes

Sync changes only links and commands that the factory created, and always ends with a summary.

### Causes

- `cleanup_stale_links` treats every dangling link, and every link into the Gemini config folder, as its own.
- `ensure_link` runs `ln -sfn` whatever the current target is.
- `sync_opencode_commands` compares the previous list of commands with the filtered selection instead of all skills.
- Under `set -e`, the failed `cmd_summary="$(...)"` assignment ends the script before the summary.

## 2. Solution proposed

### Description

Sync recognizes its own links because they point into the factory's `skills/` folder. It leaves everything else alone and reports conflicts.

### Validation criteria

- [ ] A link pointing outside the factory's `skills/` folder is still there after a sync, including when its target is missing.
- [ ] After a full sync, `--stage 01-intake` leaves the commands of all other stages in place.
- [ ] `--check` with a missing command prints the `CHECK FAILED` summary and exits non-zero.
- [ ] A factory link to a skill that was deleted from the factory is still removed.
- [ ] A same-named link pointing elsewhere is never replaced without a message.
- [ ] The Antigravity location in the README matches what the script does.

## 3. Implementation plan

1. Limit `cleanup_stale_links` to targets inside `$SKILLS_ROOT`.
2. In `ensure_link`, detect a link that points outside the factory before replacing it.
3. Pass all skill and alias names to the OpenCode step, and remove a command only when its skill no longer exists. Keep unselected entries in the manifest.
4. Capture the Python exit code without triggering `set -e`.
5. Align the Antigravity behavior with the README.

### Decisions

- **Same-named links:** keep the user's link and report a conflict. `--replace-links` replaces it.
- **Antigravity installation:** remove that location from the README. The script no longer checks it either.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Add your own link to `~/.claude/skills` in a temporary home folder, then run `./sync_skills.sh`.
   - Pass: Your link is still there.
   - Fail: The output says `REMOVED stale` for your link.
2. Run a full sync, then `./sync_skills.sh --stage 01-intake`, and list the OpenCode commands.
   - Pass: All commands are still there.
   - Fail: Commands from other stages are missing.

#### Unit tests

Not applicable: the behavior depends on links on disk, so it is covered by the integration tests below.

#### Integration tests

- `tests/test_sync_skills.sh`, temporary home with a foreign link and a dangling foreign link: both survive.
- `tests/test_sync_skills.sh`, stale link into the factory: removed.
- `tests/test_sync_skills.sh`, full sync then `--stage`: the number of commands is unchanged.
- `tests/test_sync_skills.sh`, one command deleted: `--check` prints its summary and exits non-zero.
- `tests/test_sync_skills.sh`, same-named foreign link: a message is printed.
- `tests/test_sync_skills.sh`, Antigravity folder: matches the documented behavior.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
