## Manual Verification for Issue #16

All steps passed.

**Verification PDF:** [issue-16.pdf](https://github.com/remitoudic/tomorrow_Factory/blob/feat/16-test-factory-scripts-in-ci/docs/testing/issue_16_manual_checks/issue-16.pdf) (contains all steps and screenshots).

---

### 1. Fresh clone runs all factory tests locally with ./tests/run.sh
- **Action:** Clone the branch into a fresh directory and run ./tests/run.sh as documented in README.md.
- **Expected:** All tests run without access to real repositories and print ALL TESTS PASSED.
- **Result:** Passed. All 15 test suites passed in the fresh clone and printed ALL TESTS PASSED.

![1. Fresh clone runs all factory tests locally with ./tests/run.sh](docs/testing/issue_16_manual_checks/step1.png)

### 2. Adding a skill missing from factory.manifest.yaml fails and names it
- **Action:** Add skills/01-intake/unlisted-skill/SKILL.md without updating factory.manifest.yaml and run ./tests/run.sh manifest.
- **Expected:** The check fails non-zero and names 'unlisted-skill'.
- **Result:** Passed. test_manifest.py exited non-zero and reported: Skill on disk missing from factory.manifest.yaml: unlisted-skill.

![2. Adding a skill missing from factory.manifest.yaml fails and names it](docs/testing/issue_16_manual_checks/step2.png)
