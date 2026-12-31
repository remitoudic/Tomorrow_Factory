---
title: Find posted reports in long issues every time
type: bug
---

## 1. Problem

- **What is wrong.** Some checks do not find a text that is there. `wt_state.sh` can print `comment: missing` and `NEXT=phase3-post` although the test report is posted, and `ship_pr.sh` then blocks a finished pull request. With a very long issue this happens every time. With a short one it happens by chance: the check `validate` on `main` failed once for this reason (run 52750875333).
- **What changes.** The result of these checks depends only on the text, not on its length or on timing.
- **Causes.** The scripts use `printf … | grep -q` together with `set -o pipefail`. `grep -q` stops at the first match. If `printf` is still writing, it ends with an error, and `pipefail` turns the match into "not found". A test with 20,000 lines failed 400 of 400 times. `Inferred:` the failure on `main` has the same cause, because the simulated issue contained the report text.

## 2. Solution proposed

- **Description.** The scripts pass the text to `grep` without a pipe that can break.
- **Validation criteria.**
  - `wt_state.sh` finds the posted report in an issue with more than 20,000 lines.
  - `ship_pr.sh` finds `PREFLIGHT OK` also when the preflight prints a very long text.
  - `wt_test.sh` still tells an empty test command from a real one, also for a very long command.
  - `clean_wt.sh` keeps a worktree without commits also in a project with a long history.
  - No script that uses `pipefail` contains a pipe into `grep -q`. A test checks this.

## 3. Implementation plan

1. Replace the pipes into `grep -q` in `wt_state.sh`, `wt_test.sh`, `wt_preflight.sh`, and `ship_pr.sh`.
2. Check the other scripts for the same pattern.
3. Add tests with long texts, and a test that finds the pattern in new code.

## 4. Testing strategy

### Manual testing

1. In a test repository with a simulated GitHub, post the report text in an issue with 20,000 more lines and run `wt_state.sh`. Pass: it prints `comment: posted`. Fail: it prints `comment: missing`.
2. Run the same command 50 times with a short issue. Pass: the result is always the same. Fail: it changes.

### Unit tests

- The search for the pattern finds no pipe into `grep -q` in scripts with `pipefail`.

### Integration tests

- `wt_state.sh` with a very long issue: `comment: posted`.
- `ship_pr.sh` with a very long preflight output: the preflight gate is open.
- `wt_test.sh` with a very long test command: the command runs.

### End-to-end tests

Not applicable: the change has no user interface.
