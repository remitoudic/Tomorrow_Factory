---
title: Clean up worktrees in folders with spaces
type: bug
---

## 1. Problem

### What is wrong

When the parent folder contains a space, such as `my projects/`, `clean_wt.sh` never finds the worktrees. Reproduced: a worktree that is listed for removal in a normal folder gives `no merged worktrees to remove` in `my projects/`. Merged worktrees pile up without a warning.

### What changes

Cleanup gives the same result whether or not the path contains spaces.

### Causes

`clean_wt.sh` reads `git worktree list --porcelain` with `awk '{print $2}'`, which cuts the path at the first space. `wt_state.sh` and `ship_pr.sh` already use `substr($0, 10)`, which keeps the whole path.

## 2. Solution proposed

### Description

The script reads the full worktree path and then classifies it as usual.

### Validation criteria

- [ ] A merged worktree under a folder with spaces is listed as `REMOVE`.
- [ ] `--apply` removes that worktree and its local branch.
- [ ] The main checkout is never listed, even when its path contains spaces.

## 3. Implementation plan

1. Replace `print $2` with `print substr($0, 10)` in the worktree loop of `clean_wt.sh`.
2. Check the other scripts for path handling that splits on spaces.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Create a test repository inside a folder named `my projects`, merge a worktree's branch, then run `clean_wt.sh --dry-run`.
   - Pass: The worktree is listed as `REMOVE`.
   - Fail: The output says there is nothing to remove.

#### Unit tests

- `tests/test_clean_wt.sh`: a porcelain line with spaces in the path returns the full path.

#### Integration tests

- Temporary repository under a path with spaces: `--apply` removes the merged worktree and keeps the main checkout.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
