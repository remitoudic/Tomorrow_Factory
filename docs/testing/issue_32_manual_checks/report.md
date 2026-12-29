## Manual Verification for Issue #32

All steps passed.

**Verification PDF:** [issue-32.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/32-worktree-stack-never-touches-another-stack/docs/testing/issue_32_manual_checks/issue-32.pdf) (contains all steps and screenshots).

---

### 1. Resetting one worktree keeps the data of the other
- **Action:** Start worktrees 1 and 2 of a sample Docker app, save a note in each, then run wt_up.sh 1 --reset-db.
- **Expected:** The note in worktree 1 is gone. The note in worktree 2 is still there.
- **Result:** Passed. Only the data of worktree 1 was reset.

![1. Resetting one worktree keeps the data of the other](docs/testing/issue_32_manual_checks/step1.png)

### 2. A fixed address is refused
- **Action:** Set FACTORY_HEALTH_URL to a fixed address that app 2 answers, then run wt_up.sh 3 demo.
- **Expected:** The script stops and names FACTORY_HEALTH_URL, without printing READY.
- **Result:** Passed. The script stops and names the setting.

![2. A fixed address is refused](docs/testing/issue_32_manual_checks/step2.png)

### 3. A volume with a fixed name is refused
- **Action:** Give the volume in the Compose file of worktree 1 a fixed name, then run wt_up.sh 1.
- **Expected:** The script names the volume and starts nothing.
- **Result:** Passed. The script names the volume, and nothing was started.

![3. A volume with a fixed name is refused](docs/testing/issue_32_manual_checks/step3.png)
