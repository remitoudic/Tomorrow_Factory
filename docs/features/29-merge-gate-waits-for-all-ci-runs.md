---
title: Block merging until every CI run has finished
type: bug
---

## 1. Problem

### What is wrong

A PR can be merged before its tests have run. This was found in the review of PR #21 and reproduced with simulated GitHub answers.

1. `ship_pr.sh` stops waiting at the first visible check. With only a fast `lint` check registered, it reports `CI checks green (1 passed)`, and a test workflow that registers later is missed.
2. A single deployment status, such as `vercel`, passes the gate in a repository without any CI workflow.
3. `wt_test.sh` can succeed without testing: `exit 0` in one command skips the checks after it, and a blank or comment-only command prints `TESTS OK`.
4. A failed check whose name starts with a newline is counted as green.

### What changes

The merge gate passes only when GitHub Actions ran for the exact commit and everything has finished successfully. `wt_test.sh` passes only when every configured check ran and succeeded.

### Causes

- The wait loop in `ship_pr.sh` runs only while there are no checks at all.
- The gate counts every kind of check, not only CI workflows.
- Failures are detected from a list of names, not from a number.
- `wt_test.sh` runs each command in its own shell process.

## 2. Solution proposed

### Description

The gate reads the workflow runs and the checks of the PR's head commit. It waits until the list has stopped growing, then requires at least one successful GitHub Actions check and no unfinished or failed one. It reads them again just before the merge. `wt_test.sh` runs each command in a subshell and treats blank or comment-only commands as not configured.

### Validation criteria

- [ ] A PR whose only success is a deployment status fails the CHECKS gate.
- [ ] A check that registers after the first green one, and is pending or fails, blocks the merge.
- [ ] An unfinished workflow run for the head commit blocks the merge.
- [ ] A failed check blocks the merge whatever its name is.
- [ ] A PR whose GitHub Actions checks have all succeeded passes the gate.
- [ ] `exit 0` in one test command does not skip the next check.
- [ ] A blank or comment-only test command counts as not configured.

## 3. Implementation plan

1. In `ship_pr.sh`, read the number of checks, GitHub Actions checks and failures as numbers. Use names only in messages.
2. Read the workflow runs of the head commit with `gh run list --commit`. An unreadable answer blocks the merge.
3. Wait until the checks have stayed the same for a settling time, limited by `FACTORY_CI_WAIT_SECONDS`.
4. Check again directly before `gh pr merge`.
5. In `wt_test.sh`, run each command in a subshell and ignore blank and comment-only commands.
6. Update the skill documentation and the example configuration.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Run `ship_pr.sh <id> --dry-run` for a PR with one green `lint` check while a test check registers a moment later.
   - Pass: the CHECKS gate fails and names the unfinished check.
   - Fail: the output contains `CI checks green`.
2. Set a backend test command that contains `exit 0` and a frontend command that fails, then run `wt_test.sh <id>`.
   - Pass: the script exits with a non-zero code.
   - Fail: it exits with 0.

#### Unit tests

- `tests/test_ship_checks.sh`, deployment status only: blocked.
- `tests/test_ship_checks.sh`, late pending check and late failed check: blocked.
- `tests/test_ship_checks.sh`, failed check with an unusual name: blocked.
- `tests/test_wt_test.sh`, `exit 0` and `set +e` do not hide the next failing check; blank and comment-only commands count as not configured.

#### Integration tests

- Fake `gh` whose answers change between calls: a check that fails after the gates pass stops the merge command.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
