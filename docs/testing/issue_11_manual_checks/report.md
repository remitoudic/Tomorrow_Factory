## Manual Verification for Issue #11

All steps passed.

**Verification PDF:** [issue-11.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/11-read-report-verdicts-and-ai-footers/docs/testing/issue_11_manual_checks/issue-11.pdf) (contains all steps and screenshots).

---

### 1. A linked AI footer is found
- **Action:** In a test worktree, commit with a footer that links to the AI tool, then run wt_preflight.sh 9.
- **Expected:** The check fails and names the commit.
- **Result:** Passed. The check fails and names the commit.

![1. A linked AI footer is found](docs/testing/issue_11_manual_checks/step1.png)

### 2. A failed German report is not posted
- **Action:** Run post_report.sh in test mode on a report with the result Nicht bestanden.
- **Expected:** The script refuses to post.
- **Result:** Passed. The script refuses to post.

![2. A failed German report is not posted](docs/testing/issue_11_manual_checks/step2.png)

### 3. A passed step may mention a failure
- **Action:** Run post_report.sh in test mode on a report whose passed step describes a failed-login banner.
- **Expected:** The report is accepted.
- **Result:** Passed. The report is accepted.

![3. A passed step may mention a failure](docs/testing/issue_11_manual_checks/step3.png)
