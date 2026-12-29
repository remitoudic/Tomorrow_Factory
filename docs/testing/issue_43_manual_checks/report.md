## Manual Verification for Issue #43

All steps passed.

**Verification PDF:** [issue-43.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/43-reject-invalid-issue-ids/docs/testing/issue_43_manual_checks/issue-43.pdf) (contains all steps and screenshots).

---

### 1. The state of another repository is safe
- **Action:** In repository A, run wt_down.sh --purge with an ID that points to the state of worktree 12 in repository B. Then list that state.
- **Expected:** The script reports an invalid issue ID, and the state of repository B is still there.
- **Result:** Passed. The ID is rejected, and the state of repository B is still there.

![1. The state of another repository is safe](docs/testing/issue_43_manual_checks/step1.png)

### 2. An ID with a slash creates nothing
- **Action:** Run wt_up.sh a/b demo --worktree-only, then list the worktrees and branches.
- **Expected:** The script reports an invalid issue ID. There is no new worktree or branch.
- **Result:** Passed. The ID is rejected, and only worktree 12 exists.

![2. An ID with a slash creates nothing](docs/testing/issue_43_manual_checks/step2.png)

### 3. An ID that is not a number still works
- **Action:** Run wt_up.sh e2e demo --worktree-only, then wt_down.sh e2e --purge.
- **Expected:** The worktree is created, and then its state is removed.
- **Result:** Passed. Both scripts accept the ID.

![3. An ID that is not a number still works](docs/testing/issue_43_manual_checks/step3.png)
