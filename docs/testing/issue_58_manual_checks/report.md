## Manual Verification for Issue #58

All steps passed.

**Verification PDF:** [issue-58.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/feat/58-require-review/docs/testing/issue_58_manual_checks/issue-58.pdf) (contains all steps and screenshots).

---

### 1. An approved review sets the status
- **Action:** In a test repository with a simulated GitHub, run a review that approves and post the result.
- **Expected:** The status independent-review of the newest commit is success.
- **Result:** Passed. The status is success.

![1. An approved review sets the status](docs/testing/issue_58_manual_checks/step1.png)

### 2. A withdrawal sets the status to failure
- **Action:** Withdraw the approval.
- **Expected:** The status is failure.
- **Result:** Passed. The status is failure.

![2. A withdrawal sets the status to failure](docs/testing/issue_58_manual_checks/step2.png)

### 3. An agent cannot release a pull request
- **Action:** Run the release command without a terminal, as an agent does.
- **Expected:** The command refuses, and no status is set.
- **Result:** Passed. The command refuses, and no status is set.

![3. An agent cannot release a pull request](docs/testing/issue_58_manual_checks/step3.png)

### 4. The owner releases a small pull request
- **Action:** Run the same command in a terminal and type the number of the pull request.
- **Expected:** The command shows the changed files first and then sets the status for this commit.
- **Result:** Passed. The file is shown, and the status is success.

![4. The owner releases a small pull request](docs/testing/issue_58_manual_checks/step4.png)
