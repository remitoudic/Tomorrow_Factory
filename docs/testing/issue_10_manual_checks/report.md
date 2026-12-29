## Manual Verification for Issue #10

All steps passed.

**Verification PDF:** [issue-10.pdf](https://github.com/remitoudic/Remus007_Code_Factory/blob/fix/10-skill-sync-keeps-foreign-links/docs/testing/issue_10_manual_checks/issue-10.pdf) (contains all steps and screenshots).

---

### 1. Your own links stay
- **Action:** In a temporary home folder, link your own issues skill and a skill on a missing drive into ~/.claude/skills. Run sync_skills.sh.
- **Expected:** Both links are still there, and the link with the name of a factory skill is reported.
- **Result:** Passed. Both links are still there, and the conflict is reported.

![1. Your own links stay](docs/testing/issue_10_manual_checks/step1.png)

### 2. Your link is replaced only on request
- **Action:** Run sync_skills.sh --replace-links.
- **Expected:** The issues link now points to the factory. The other link is unchanged.
- **Result:** Passed. Only the issues link was switched.

![2. Your link is replaced only on request](docs/testing/issue_10_manual_checks/step2.png)

### 3. Syncing one stage keeps the other commands
- **Action:** Count the OpenCode commands, run sync_skills.sh --stage 01-intake, and count again.
- **Expected:** The number of commands is the same.
- **Result:** Passed. All commands are still there.

![3. Syncing one stage keeps the other commands](docs/testing/issue_10_manual_checks/step3.png)

### 4. The check always ends with a summary
- **Action:** Delete one OpenCode command and run sync_skills.sh --check.
- **Expected:** The missing command is named, and CHECK FAILED is printed.
- **Result:** Passed. The missing command is named, and the summary is printed.

![4. The check always ends with a summary](docs/testing/issue_10_manual_checks/step4.png)
