---
title: Keep unmerged work when cleaning up worktrees
type: bug
---

## 1. Problem

### What is wrong

`clean_wt.sh` calls itself fail-closed, but it removes worktrees whose work was never merged. Both cases were reproduced in a throwaway repository:

1. A new worktree with no commits yet is listed as `REMOVE`. An agent that has just started an issue can lose its workspace.
2. A worktree whose branch has a merged PR **plus a newer, unpushed commit** is removed with `--apply`. Its local branch is then deleted with `git branch -D`, so the commit is reachable only through the reflog or `git fsck`.

### What changes

A worktree is removed only when every commit in it is part of the merged work. New worktrees and worktrees with later commits are kept, with a reason.

### Causes

- A branch with no commits of its own is an ancestor of the default branch, so the `merge-base --is-ancestor` check marks it `MERGED` (`skills/02-build/clean-wt/scripts/clean_wt.sh`, `classify_worktree`).
- When GitHub reports a merged PR for the branch name, the script never compares the PR's head commit with the local `HEAD`.

## 2. Solution proposed

### Description

For each worktree, the script compares the local `HEAD` with the head commit of the merged PR. It prints `KEEP` with a reason when there are no commits yet, or when local commits are missing from the merged PR.

### Validation criteria

- [ ] A clean worktree with no commits beyond the default branch, and no merged PR, is printed as `KEEP` with the reason `no commits yet`.
- [ ] A worktree with a merged PR and one later local commit is printed as `KEEP` with the reason `commits after merge`, and `--apply` leaves its worktree and branch in place.
- [ ] A worktree whose `HEAD` equals the merged PR's head commit is still removed by `--apply`.
- [ ] The unused `wt-e2e` worktree can still be removed when its ID is passed explicitly, as `run-e2e-local` requires.

## 3. Implementation plan

1. Add `headRefOid` to the `gh pr list --json` fields in `pr_state_for_branch`.
2. In `classify_worktree`, for a merged PR, require the local `HEAD` to equal `headRefOid` or be an ancestor of it. Otherwise keep the worktree.
3. For the ancestor fallback, keep the worktree when the branch has no commits of its own, unless its ID was passed explicitly.
4. Update the safety rules in `skills/02-build/clean-wt/SKILL.md`.
5. Add `tests/run.sh`, a shared test helper, and a CI step that runs the tests, so that this fix and the following ones are tested before they are merged. The wider test coverage stays in issue #16.

```mermaid
flowchart TD
    A["Worktree"] --> B{"Merged PR for the branch?"}
    B -->|"Yes"| C{"HEAD contained in the PR head?"}
    C -->|"Yes"| R["REMOVE"]
    C -->|"No"| K1["KEEP: commits after merge"]
    B -->|"No"| D{"Branch has its own commits?"}
    D -->|"No"| F{"ID passed explicitly?"}
    F -->|"Yes"| R
    F -->|"No"| K2["KEEP: no commits yet"]
    D -->|"Yes"| E{"Contained in the default branch?"}
    E -->|"Yes"| R
    E -->|"No"| K3["KEEP: not merged"]
```

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Create a worktree with `wt_up.sh 7 demo --worktree-only`, then run `clean_wt.sh --dry-run`.
   - Pass: `wt-7` is listed as `KEEP` with `no commits yet`.
   - Fail: `wt-7` is listed as `REMOVE`.
2. In a test repository, merge a worktree's PR, add another commit in that worktree, then run `clean_wt.sh --apply <id>`.
   - Pass: The worktree, branch, and commit still exist.
   - Fail: The worktree or branch is gone.

#### Unit tests

- `tests/test_clean_wt.sh`, no commits: classified `KEEP`.
- `tests/test_clean_wt.sh`, `HEAD` equal to `headRefOid`: classified `REMOVE`.
- `tests/test_clean_wt.sh`, `HEAD` ahead of `headRefOid`: classified `KEEP`.
- `tests/test_clean_wt.sh`, no commits but ID passed explicitly: classified `REMOVE`.

#### Integration tests

- Temporary git repository plus a fake `gh` that reports a merged PR: `--apply` removes only the worktree whose commits are all in the PR.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
