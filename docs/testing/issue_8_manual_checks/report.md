## Manual Verification for Issue #8

All steps passed.

**Verification PDF:** [issue-8.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/8-separate-state-for-each-repository/docs/testing/issue_8_manual_checks/issue-8.pdf) (contains all steps and screenshots).

---

### 1. Two repositories have separate state
- **Action:** Run wt_up.sh 12 --worktree-only in two repositories with the same folder name, then factory wt-env 12 in both.
- **Expected:** The two env files are in different folders.
- **Result:** Passed. The env files are in two different folders.

![1. Two repositories have separate state](docs/testing/issue_8_manual_checks/step1.png)

### 2. Cleanup in one repository ignores the other
- **Action:** Leave old state for issue 50 in the first repository, then run clean_wt.sh --dry-run there.
- **Expected:** Only the old state of the first repository is listed.
- **Result:** Passed. Only the state of the first repository is listed.

![2. Cleanup in one repository ignores the other](docs/testing/issue_8_manual_checks/step2.png)

### 3. After --apply, the state of the other repository is still there
- **Action:** Run clean_wt.sh --apply in the first repository, then factory wt-env 12 in the second.
- **Expected:** The old state is removed, and the second repository still has its env file.
- **Result:** Passed. Only the old state of the first repository was removed.

![3. After --apply, the state of the other repository is still there](docs/testing/issue_8_manual_checks/step3.png)
