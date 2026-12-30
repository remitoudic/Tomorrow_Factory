## Manual Verification for Issue #50

All steps passed.

**Verification PDF:** [issue-50.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/docs/50-verification-report/docs/testing/issue_50_manual_checks/issue-50.pdf) (contains all steps and screenshots).

---

### 1. A member without write access cannot approve
- **Action:** In a test repository with a simulated GitHub, a member of the organization posted an approval. The person can only read the repository. Run ship_pr.sh 1 --dry-run.
- **Expected:** The REVIEW gate says that there is no independent review.
- **Result:** Passed. The approval does not count, and the gate stays closed.

![1. A member without write access cannot approve](docs/testing/issue_50_manual_checks/step1.png)

### 2. The same approval counts with write access
- **Action:** Give the same person write permission and run it again.
- **Expected:** The REVIEW gate is open.
- **Result:** Passed. The approval counts.

![2. The same approval counts with write access](docs/testing/issue_50_manual_checks/step2.png)

### 3. A withdrawal is always the last comment
- **Action:** Post an approval that takes four seconds, and withdraw it from a second process while it is being posted. Then list the comments in the order in which they arrived.
- **Expected:** The withdrawal is the last comment.
- **Result:** Passed. The withdrawal waits for the approval and is posted last.

![3. A withdrawal is always the last comment](docs/testing/issue_50_manual_checks/step3.png)

### 4. A result that would not count is not posted
- **Action:** Take the write permission away and try to withdraw the approval.
- **Expected:** The command refuses and says why. Nothing is posted.
- **Result:** Passed. The command refuses, and nothing is posted.

![4. A result that would not count is not posted](docs/testing/issue_50_manual_checks/step4.png)
