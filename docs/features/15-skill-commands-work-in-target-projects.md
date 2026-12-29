---
title: Make skill commands work inside target projects
type: bug
---

## 1. Problem

### What is wrong

The skills tell agents to run commands such as `skills/04-ship/issue-solving/scripts/wt_up.sh`. Those paths exist only in the factory repository, but the agent works in the target project, where they fail with "no such file". The agent has to guess the real location.

This affects `issue-implementation`, `clean-wt`, `run-e2e-local`, `issue-testing`, `issue-solving`, and `issue-shipping`.

### What changes

Every command in an installed skill works when copied from the target project's folder.

### Causes

The commands are written relative to the factory repository, while `sync_skills.sh` installs only links in the agents' skill folders. No skill explains how to find the factory folder.

## 2. Solution proposed

### Description

Skills refer to the factory scripts in a way that works from any folder and with every supported agent.

### Validation criteria

- [ ] From a target project, each script command in the six skills finds its script.
- [ ] The commands work for every agent folder that `sync_skills.sh` installs to.
- [ ] A CI check fails when a skill refers to a script that does not exist.
- [ ] Cleanup reminders shown to the user contain a command that works when pasted into a terminal.

## 3. Implementation plan

1. Install one `factory` CLI wrapper (`scripts/factory`) into `${FACTORY_BIN_DIR:-$HOME/.local/bin}/factory` via `sync_skills.sh`.
2. Update the commands in the affected `SKILL.md` files and in `issue-solving/references/templates.md` to invoke `factory <subcommand>` (and `$(factory path)/...` for non-executable template files).
3. Add a check that extracts script paths and `factory` subcommands from the skills and confirms that each one exists.
4. Describe the convention in `skills/README.md`.

### Decision

Install one `factory` CLI wrapper (`scripts/factory`, linked to `~/.local/bin/factory` or `$FACTORY_BIN_DIR/factory` by `sync_skills.sh`) that resolves the factory checkout through its symlink and dispatches to the underlying scripts.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Install the skills, open an agent in another project, and ask it to run the `clean-wt` preview.
   - Pass: The script runs on the first attempt.
   - Fail: The shell reports that the file does not exist.
2. Copy the cleanup reminder from the end of a run into a terminal in the target project.
   - Pass: The command starts.
   - Fail: The shell reports that the file does not exist.

#### Unit tests

- `tests/test_skill_references.py`: every script path in a `SKILL.md` resolves to a file.
- `tests/test_skill_references.py`: a made-up path is reported.

#### Integration tests

- Temporary home folder plus a separate project: after a sync, each documented command starts with `--help` for scripts that support it, from the project folder and for each agent folder.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
