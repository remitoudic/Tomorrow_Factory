## Manual Verification for Issue #3

All steps passed.

**Verification PDF:** [issue-3.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/3-clean-wt-keeps-unmerged-work/docs/testing/issue_3_manual_checks/issue-3.pdf) (contains all steps and screenshots).

---

### 1. A new worktree is kept
- **Action:** Create worktree 7 without commits and run clean_wt.sh --dry-run.
- **Expected:** wt-7 is listed as KEEP with 'no commits yet'.
- **Result:** Passed. wt-7 is listed as KEEP with 'no commits yet', and nothing is marked for removal.

![1. A new worktree is kept](docs/testing/issue_3_manual_checks/step1.png)

### 2. A commit made after the merge survives
- **Action:** Merge the PR of worktree 8 (simulated GitHub response), add another commit, then run clean_wt.sh --apply 8.
- **Expected:** The worktree, branch, and commit still exist.
- **Result:** Passed. The worktree is kept with 'commits after merge of PR #5', and its branch still has the later commit.

![2. A commit made after the merge survives](docs/testing/issue_3_manual_checks/step2.png)
