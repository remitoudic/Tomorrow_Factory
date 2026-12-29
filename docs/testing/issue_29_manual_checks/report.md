## Manual Verification for Issue #29

All steps passed.

**Verification PDF:** [issue-29.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/29-merge-gate-waits-for-all-ci-runs/docs/testing/issue_29_manual_checks/issue-29.pdf) (contains all steps and screenshots).

---

### 1. A check that registers late stops the merge
- **Action:** The lint check of a PR is green, and the tests check registers a moment later. Run ship_pr.sh 9 --dry-run (GitHub answers are simulated).
- **Expected:** The CHECKS gate stops the merge and names the unfinished check.
- **Result:** Passed. The merge is stopped, and the unfinished tests check is named.

![1. A check that registers late stops the merge](docs/testing/issue_29_manual_checks/step1.png)

### 2. A preview deployment does not count as CI
- **Action:** Run ship_pr.sh 9 --dry-run for a PR whose only green status is a preview deployment.
- **Expected:** The CHECKS gate stops the merge and asks for a CI workflow.
- **Result:** Passed. The merge is stopped, and the message asks for a CI workflow.

![2. A preview deployment does not count as CI](docs/testing/issue_29_manual_checks/step2.png)

### 3. exit 0 in one test command does not skip the next check
- **Action:** Set a backend test command with exit 0 and a frontend command that returns an error, then run wt_test.sh 9.
- **Expected:** Both commands run, and the script ends with exit code 1.
- **Result:** Passed. Both commands ran, and the script ended with exit code 1.

![3. exit 0 in one test command does not skip the next check](docs/testing/issue_29_manual_checks/step3.png)
