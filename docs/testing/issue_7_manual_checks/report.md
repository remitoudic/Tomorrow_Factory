## Manual Verification for Issue #7

All steps passed.

**Verification PDF:** [issue-7.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/7-isolate-parallel-worktree-stacks/docs/testing/issue_7_manual_checks/issue-7.pdf) (contains all steps and screenshots).

---

### 1. Two worktrees run side by side
- **Action:** Start worktrees 1 and 2 of a sample Docker app and open both addresses with curl.
- **Expected:** Both apps load, at different addresses.
- **Result:** Passed. Both apps respond, on ports 25000 and 25002.

![1. Two worktrees run side by side](docs/testing/issue_7_manual_checks/step1.png)

### 2. Stopping one worktree leaves the other running
- **Action:** Stop worktree 1 with wt_down.sh, then open both apps again.
- **Expected:** App 1 is stopped. App 2 still works with its data.
- **Result:** Passed. App 1 is stopped, and app 2 still responds with its data.

![2. Stopping one worktree leaves the other running](docs/testing/issue_7_manual_checks/step2.png)

### 3. READY needs a responding app
- **Action:** Set a stack command that starts nothing and run wt_up.sh 3 with a 3-second limit.
- **Expected:** It stops after the time limit and names the health address, without printing READY.
- **Result:** Passed. It stops with exit code 1 and names the health address.

![3. READY needs a responding app](docs/testing/issue_7_manual_checks/step3.png)
