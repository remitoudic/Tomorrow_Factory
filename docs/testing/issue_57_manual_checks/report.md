## Manual Verification for Issue #57

All steps passed.

**Verification PDF:** [issue-57.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/57-optional-macos-check/docs/testing/issue_57_manual_checks/issue-57.pdf) (contains all steps and screenshots).

---

### 1. A macOS check without a machine does not block
- **Action:** In a test repository with a simulated GitHub, validate has passed and the macOS check was cancelled because there was no machine. Name the workflow in FACTORY_OPTIONAL_WORKFLOWS and run ship_pr.sh 1 --dry-run.
- **Expected:** The CI gate is open and names the check that it did not wait for.
- **Result:** Passed. The gate is open and names validate-macos.

![1. A macOS check without a machine does not block](docs/testing/issue_57_manual_checks/step1.png)

### 2. A macOS check that failed still blocks
- **Action:** Let the macOS check fail and run the same command.
- **Expected:** The CI gate blocks and names the check.
- **Result:** Passed. The gate blocks and names validate-macos.

![2. A macOS check that failed still blocks](docs/testing/issue_57_manual_checks/step2.png)

### 3. Nothing changes without the setting
- **Action:** Cancel the macOS check again and run the command without the setting.
- **Expected:** The CI gate blocks, as before.
- **Result:** Passed. The gate blocks.

![3. Nothing changes without the setting](docs/testing/issue_57_manual_checks/step3.png)
