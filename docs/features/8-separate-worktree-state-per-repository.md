---
title: Keep worktree state separate for each repository
type: bug
---

## 1. Problem

### What is wrong

All repositories share one state folder, `~/.cache/code-factory-wt/<issue-id>`. Two problems follow:

- Running `clean_wt.sh` in repository A lists repository B's active state for removal (reproduced), and `--apply` deletes it.
- Issue 12 in two repositories uses the same folder, so each overwrites the other's `env` file and test results.

### What changes

State belongs to one repository. Cleaning or running an issue in one never affects another.

### Causes

`FACTORY_STATE_ROOT` contains no repository name, and entries are named only by issue ID. `clean_wt.sh` treats any entry without a live worktree in the current repository as an orphan.

## 2. Solution proposed

### Description

Each repository gets its own folder under the state root. Cleanup looks only in the current repository's folder.

### Validation criteria

- [ ] `wt_up.sh 12` in repositories A and B creates two separate state folders.
- [ ] `clean_wt.sh --apply` in A does not remove B's state.
- [ ] `clean_wt.sh --apply` in A still removes A's state for worktrees that no longer exist.
- [ ] Existing state in the old layout is not deleted automatically.
- [ ] The `source` commands in the skill files point to the new location.

## 3. Implementation plan

1. Add a function in `factory_env.sh` that returns a stable, readable key for a repository, such as its name plus a short hash of its main checkout path.
2. Use `<state root>/<repository key>/<issue-id>` in `wt_lib.sh` and `clean_wt.sh`.
3. Print the exact `env` path from `wt_up.sh`, and replace the hardcoded path in `issue-solving`, `issue-implementation`, and `issue-testing`.
4. Mention the old folders in the documentation so that users can remove them.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Run `wt_up.sh 12 --worktree-only` in two repositories, then `clean_wt.sh --dry-run` in the first.
   - Pass: The second repository's state is not mentioned.
   - Fail: The second repository's state is listed as `REMOVE cache`.

#### Unit tests

- `tests/test_factory_env.sh`: two repositories with the same folder name in different locations get different keys.
- `tests/test_factory_env.sh`: a repository and its worktrees get the same key.

#### Integration tests

- Two temporary repositories with the same issue ID: separate `env` files, and `--apply` in A keeps B's state.
- A repository with an orphaned state folder: `--apply` removes it.
- A folder in the old layout: still present after `--apply`.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
