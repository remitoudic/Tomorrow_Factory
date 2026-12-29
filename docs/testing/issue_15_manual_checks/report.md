## Manual Verification for Issue #15

All steps passed.

**Verification PDF:** [issue-15.pdf](https://github.com/remitoudic/tomorrow_Factory/blob/fix/15-skill-commands-work-in-target-projects/docs/testing/issue_15_manual_checks/issue-15.pdf) (contains all steps and screenshots).

---

### 1. Installed factory CLI runs clean-wt preview from a separate target project
- **Action:** Sync skills into an isolated HOME, cd into a separate target repository, and run factory clean-wt --dry-run.
- **Expected:** sync_skills.sh installs ~/.local/bin/factory and factory clean-wt --dry-run executes cleanly for the target repository.
- **Result:** Passed. sync_skills.sh linked factory and factory clean-wt --dry-run ran on the first attempt from the target project.

![1. Installed factory CLI runs clean-wt preview from a separate target project](docs/testing/issue_15_manual_checks/step1.png)

### 2. Copy-pasted cleanup reminder command works from the target project
- **Action:** Run the cleanup reminder command (factory clean-wt --apply) inside the separate target repository.
- **Expected:** The command starts and completes without 'no such file or directory'.
- **Result:** Passed. factory clean-wt --apply started and ran cleanly inside the target repository.

![2. Copy-pasted cleanup reminder command works from the target project](docs/testing/issue_15_manual_checks/step2.png)
