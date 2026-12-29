---
title: Reject invalid issue IDs in the worktree scripts
type: bug
---

## 1. Problem

### What is wrong

The worktree scripts put the issue ID into folder paths without checking it. An ID that contains a path therefore reaches folders outside the worktree's own state. Reproduced with two test repositories:

- `wt_down.sh ../<state folder of repository B>/12 --purge`, run in repository A, deletes the state of worktree 12 in repository B and exits with 0.
- `wt_up.sh a/b demo --worktree-only` creates the nested worktree `wt-a/b` on branch `feat/a/b-demo`.

`.` and `..` do not delete anything, but only because `rm` refuses them.

### What changes

Every worktree script stops with a clear message, before it reads or changes anything, when the issue ID is not valid.

### Causes

`state_dir` and `wt_dir` in `wt_lib.sh` join the ID to a path, and the scripts only check that the ID is not empty.

## 2. Solution proposed

### Description

A valid ID starts with a letter or a digit and has only letters, digits, `.`, `_`, and `-`. IDs that are not numbers stay valid, because the E2E skill uses `e2e`. For any other ID, the script prints the ID and the rule, and exits with 1.

### Validation criteria

- [ ] `wt_down.sh --purge` with an ID that points to the state of another repository exits with 1, and that state is still there.
- [ ] `.`, `..`, `a/b`, `../x`, an ID with a space, and an ID with a line break are rejected.
- [ ] `wt_up.sh`, `wt_down.sh`, `wt_env.sh`, `wt_e2e.sh`, `wt_test.sh`, `wt_state.sh`, `wt_preflight.sh`, and `ship_pr.sh` all reject an invalid ID.
- [ ] A rejected `wt_up.sh` call creates no worktree, branch, or state folder.
- [ ] `12`, `12b`, `e2e`, and `1.2_x-y` still work.

## 3. Implementation plan

1. Add `check_id` to `wt_lib.sh`. It stops the script when the ID does not follow the rule.
2. Call it in the eight scripts right after the arguments are read, before the settings are loaded.
3. Leave `clean_wt.sh` as it is: it only compares its IDs with the names of existing worktrees. Leave `post_report.sh` as it is: it does not use the ID in a path.

## 4. Testing strategy

#### Manual testing

Run these in disposable test repositories, never in production.

1. Create worktree 12 in two repositories. In the first, run `wt_down.sh` with `--purge` and an ID that points to the state of the second.
   - Pass: The script prints `invalid issue id`, and the state of the second repository is still there.
   - Fail: The script prints `purged state dir`.
2. Run `wt_up.sh a/b demo --worktree-only`, then list the worktrees.
   - Pass: The script prints `invalid issue id`, and there is no new worktree.
   - Fail: A worktree `wt-a/b` exists.
3. Run `wt_up.sh e2e demo --worktree-only`, then `wt_down.sh e2e --purge`.
   - Pass: The worktree is created, and its state is removed.
   - Fail: One of the scripts rejects the ID.

#### Unit tests

- `tests/test_issue_id.sh`: `check_id` accepts and rejects the IDs from the validation criteria.

#### Integration tests

- `tests/test_issue_id.sh`: each of the eight scripts rejects an invalid ID, and the state, worktrees, and branches of two repositories do not change.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
