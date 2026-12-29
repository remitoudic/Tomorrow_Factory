## Manual Verification for Issue #28

All steps passed.

**Verification PDF:** [issue-28.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/28-clean-wt-keeps-all-unmerged-and-uncommitted-work/docs/testing/issue_28_manual_checks/issue-28.pdf) (contains all steps and screenshots).

---

### 1. An uncommitted edit in reports/ is kept
- **Action:** Worktree 1 has a merged PR and an uncommitted edit in the tracked file reports/summary.md. Run clean_wt.sh --apply 1.
- **Expected:** The worktree is listed as KEEP, and the edit is still there.
- **Result:** Passed. The worktree is kept, and the edit is still in the file.

![1. An uncommitted edit in reports/ is kept](docs/testing/issue_28_manual_checks/step1.png)

### 2. A PR merged into develop does not count as merged
- **Action:** The PR of worktree 2 was merged into develop, not main. Run clean_wt.sh --apply 2.
- **Expected:** The worktree and its branch still exist.
- **Result:** Passed. The worktree and branch are kept, because main does not contain the work.

![2. A PR merged into develop does not count as merged](docs/testing/issue_28_manual_checks/step2.png)

### 3. A new worktree with a reused branch name is kept
- **Action:** Worktree 3 is new, and an older merged PR had the same branch name. Run clean_wt.sh --apply without an ID.
- **Expected:** Worktree 3 is listed as KEEP with the reason no commits yet.
- **Result:** Passed. All three worktrees are still there.

![3. A new worktree with a reused branch name is kept](docs/testing/issue_28_manual_checks/step3.png)
