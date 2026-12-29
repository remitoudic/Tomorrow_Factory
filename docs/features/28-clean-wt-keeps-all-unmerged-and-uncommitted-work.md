---
title: Stop worktree cleanup deleting uncommitted or unmerged work
type: bug
---

## 1. Problem

### What is wrong

`clean_wt.sh --apply` can still delete work. This was found in the review of PR #18. Cases 1 to 3 were reproduced in throwaway repositories.

1. An uncommitted edit to a **tracked** file in `reports/`, `screenshots/` or `*.log` is treated as a leftover test artefact, and the worktree is force-removed.
2. A PR merged into another branch, such as `develop`, counts as merged. The worktree and its local branch are deleted although `main` does not contain the commit.
3. A new worktree on a reused branch name is removed, because an older merged PR has the same branch name.
4. When `git worktree remove` refuses, the script repeats it with `--force`.

### What changes

Cleanup never removes a changed tracked file, work that is missing from the default branch, or a worktree that was just created.

### Causes

- `worktree_dirty_kind` checks only the path, not whether git tracks the file.
- `pr_state_for_branch` does not read the base branch of the PR.
- For a merged PR, the "no commits yet" check is skipped.
- The removal step falls back to `--force`.

## 2. Solution proposed

### Description

Only untracked or ignored files can be artefacts. Only a PR merged into the default branch counts as merged. A worktree without its own commits is kept unless its ID is passed, whatever PRs exist. Just before removal, the worktree is checked again, and `--force` is used only for artefacts.

### Validation criteria

- [ ] An uncommitted change to a tracked file in `reports/` keeps the worktree, with the reason `uncommitted product changes`.
- [ ] A merged worktree that holds only untracked artefacts is still removed.
- [ ] A PR merged into a branch other than the default branch keeps the worktree and its branch.
- [ ] A new worktree on a reused branch name is kept with the reason `no commits yet`, unless its ID is passed.
- [ ] A file that appears after the first check keeps the worktree and its branch, and the script exits with a non-zero code.

## 3. Implementation plan

1. In `worktree_dirty_kind`, accept an artefact only with git status `??` or `!!`, and list every untracked file.
2. Request `baseRefName` in `pr_state_for_branch`, and count a merged PR only when it matches the default branch. Open PRs count for every base.
3. In `classify_worktree`, apply the "no commits yet" check to merged PRs whose head differs from the local `HEAD`.
4. Before removal, check the worktree again. Remove the `--force` fallback. When git refuses, keep the worktree, its branch and its state folder.
5. Update the safety rules in `skills/02-build/clean-wt/SKILL.md`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. In a merged worktree, edit a tracked file in `reports/`, then run `clean_wt.sh --apply <id>`.
   - Pass: the worktree is listed as `KEEP`, and the edit is still there.
   - Fail: the worktree is gone.
2. Merge a worktree's PR into `develop`, then run `clean_wt.sh --apply <id>`.
   - Pass: the worktree and branch still exist.
   - Fail: the worktree or branch is gone.

#### Unit tests

- `tests/test_clean_wt.sh`, tracked artefact path changed: kept.
- `tests/test_clean_wt.sh`, only untracked artefacts: removed.
- `tests/test_clean_wt.sh`, PR merged into `develop`: kept.
- `tests/test_clean_wt.sh`, reused branch name: kept without an ID, removed with it.

#### Integration tests

- Temporary git repository, fake `gh`, and a stop script that creates a file: `--apply` keeps the worktree and branch and exits with a non-zero code.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
