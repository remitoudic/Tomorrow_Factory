## Manual Verification for Issue #9

All steps passed.

**Verification PDF:** [issue-9.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/9-clean-worktrees-in-folders-with-spaces/docs/testing/issue_9_manual_checks/issue-9.pdf) (contains all steps and screenshots).

---

### 1. A merged worktree is found in a folder with a space
- **Action:** In a test repository inside the folder my projects, merge the branch of worktree 1, then run clean_wt.sh --dry-run.
- **Expected:** Worktree 1 is listed as REMOVE, and the unmerged worktree 2 as KEEP.
- **Result:** Passed. Worktree 1 is listed for removal, and worktree 2 is kept.

![1. A merged worktree is found in a folder with a space](docs/testing/issue_9_manual_checks/step1.png)

### 2. Only the merged worktree is removed
- **Action:** Run clean_wt.sh --apply, then list the folder and the branches.
- **Expected:** Worktree 1 and its branch are gone. The main checkout and worktree 2 are still there.
- **Result:** Passed. Only worktree 1 and its branch were removed.

![2. Only the merged worktree is removed](docs/testing/issue_9_manual_checks/step2.png)
