---
name: run-e2e-local
description: >-
  Run the full local end-to-end suite in an isolated git worktree against an
  ephemeral test stack, fix failing specs or underlying product bugs until all
  tests are green (0 failed), commit and push the fixes, and open a pull
  request. Use when the user asks to run or fix local E2E tests, make E2E
  green, or invokes /run-e2e-local.
---

# Run Local E2E Testing (`run-e2e-local`)

Goal: bring the entire E2E test suite to **0 failed** in a final full-suite run on a branch based on `origin/${FACTORY_DEFAULT_BRANCH:-main}`, and if fixes were made, push the branch and open a pull request in the same run. If the initial full run is already 100% green, restore the dev stack, remove the unused E2E worktree/branch, and report without opening an empty PR.

All stack commands and environment settings come from `factory.config.env` (`FACTORY_E2E_CMD`, `FACTORY_STACK_UP_CMD`, `FACTORY_STACK_DOWN_CMD`, `FACTORY_BACKEND_TEST_CMD`, `FACTORY_FRONTEND_TEST_CMD`, `FACTORY_DEFAULT_BRANCH`).

## Hard Rules

- Never run E2E suites against production (`FACTORY_PROD_HEALTH_URL`) or a shared development database.
- Never commit or push directly to `${FACTORY_DEFAULT_BRANCH:-main}` or `production`.
- Never weaken tests to make the suite pass: no `test.skip`, no deleted tests or assertions, no bare `waitForTimeout`, and no blind timeout increases.
- Never change GitHub issue status; never use auto-closing keywords (`Closes #`, `Fixes #`, `Resolves #`) — use `Reference: Issue #<id>`.
- Zero AI/agent attribution in commits or PR descriptions (`Co-authored-by`, `Signed-off-by`, "Generated with", etc.).
- The stack of the main checkout is separate and keeps running. If it is down at the end of the session, start it without the worktree's variables, and never run `$FACTORY_STACK_DOWN_CMD` there, because it can delete the development data:
  ```bash
  (unset APP_PORT BACKEND_PORT COMPOSE_PROJECT_NAME; cd /path/to/main-checkout && eval "${FACTORY_STACK_UP_CMD:?take it from factory.config.env}")
  ```

## 1. Create a Dedicated E2E Worktree

Never run E2E auto-fix loops inside the main checkout:

```bash
factory e2e-worktree --repo /path/to/repo
```

`e2e_worktree.sh` creates or reuses `${FACTORY_WORKTREE_ROOT:-..}/${FACTORY_WORKTREE_PREFIX:-wt}-e2e` on a fresh `fix/e2e-<yyyymmdd>[-n]` branch from `origin/${FACTORY_DEFAULT_BRANCH:-main}` and stops if the worktree already holds uncommitted changes.

## 2. Run the Full Suite

Start the isolated test stack with `factory wt-up e2e` (using mock/sandbox external providers and an ephemeral DB copy), and source the `env` file it prints. Point the tests at `$BASE_URL`, but do not export `FACTORY_APP_URL`: it holds the address template for all worktrees. Stop the stack with `factory wt-down e2e` when done. From inside the E2E worktree, execute `$FACTORY_E2E_CMD`, directing full logs to `${TMPDIR:-/tmp}/e2e-run-1.log` rather than inside the repository. Set `PLAYWRIGHT_JSON_OUTPUT_NAME` to a file outside the repository so the JSON reporter does not write into the log.

- On macOS, wrap long full-suite runs with `caffeinate -i` so idle sleep does not stall browser workers.
- Count each test once (`passed`, `failed`, `flaky`, `skipped`).
- If a run stalls (`E2E STALLED`) due to host sleep or container lockups, inspect host/container logs and restart cleanly rather than inflating timeouts.

## 3. Fix Failures and Confirm Full-Suite Green

For each failing or flaky test:
1. Re-run the targeted spec file.
2. Inspect the error, Playwright trace/screenshot (`tests/e2e/test-results/`), spec, and product code.
3. Determine the root cause:
   - **Intentional product change:** update the spec to match current behavior (verify via `git log -p origin/${FACTORY_DEFAULT_BRANCH:-main} -- <file>`).
   - **Product bug:** fix the product code with minimal scope and add/extend a unit test (`$FACTORY_BACKEND_TEST_CMD` / `$FACTORY_FRONTEND_TEST_CMD`).
   - **Flaky timing:** synchronize on a real condition (`waitForLoadState`, `expect(...).toBeVisible()`, network response). Never add bare `waitForTimeout`.
4. Confirm flaky specs pass **twice consecutively without retries** (`Flaky: 0`).
5. **Mandatory final full-suite gate:** run `$FACTORY_E2E_CMD` across the entire suite and confirm exit code 0 with 0 failed. Cap full-suite confirmation loops at **3 rounds**; if failures persist after 3 rounds, restore the dev stack and escalate with evidence.

## 4. Commit, Push, and Open a Pull Request

- **If already green on the first run:** restore the dev stack and run `factory clean-wt --apply e2e` to clean up the unused E2E worktree.
- **If fixes were committed:**
  1. Revert any unintended screenshot/report rewrites outside intended fixes.
  2. Verify commit messages (`git log origin/${FACTORY_DEFAULT_BRANCH:-main}..HEAD --format='%h %s%n%b'`) contain no AI trailers or auto-closing keywords.
  3. Push and open the PR with a failure table (spec, cause, fix), before/after pass counts, flake status, unit test results, and neutral `Reference: Issue #<id>`.
  4. If the PR has merge conflicts, rebase onto `origin/${FACTORY_DEFAULT_BRANCH:-main}`, re-run the full suite until green, and push with `--force-with-lease`.

## 5. Report Back

Summarize:
- PR URL (or note that `origin/${FACTORY_DEFAULT_BRANCH:-main}` was already green)
- Table of failures, causes, fixes, and commit SHAs
- Initial vs final full-suite pass counts and remaining flakes
- Dev stack restoration status
- Reminder to run `factory clean-wt --apply e2e` after the PR is merged
