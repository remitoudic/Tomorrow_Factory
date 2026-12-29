## Manual Verification for Issue #4

All steps passed.

**Verification PDF:** [issue-4.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/4-repo-option-selects-the-repository/docs/testing/issue_4_manual_checks/issue-4.pdf) (contains all steps and screenshots).

---

### 1. wt_state.sh reports the requested repository
- **Action:** From repository a, run wt_state.sh 1 --repo ../../b/app.
- **Expected:** The first line shows the path of b.
- **Result:** Passed. The command was started in a and reports on b.

![1. wt_state.sh reports the requested repository](docs/testing/issue_4_manual_checks/step1.png)

### 2. ship_pr.sh checks the PR of the requested repository
- **Action:** From repository a, run ship_pr.sh 1 --repo ../../b/app --dry-run. GitHub responses are simulated; only b has an open PR, and it is deliberately not ready to merge.
- **Expected:** The gate summary shows the PR URL from b, and nothing is merged.
- **Result:** Passed. The gates run for pull request 9 in b. It is correctly not merged because the simulated PR is not ready.

![2. ship_pr.sh checks the PR of the requested repository](docs/testing/issue_4_manual_checks/step2.png)
