---
title: Fail the E2E gate when remaining tests never ran
type: bug
---

## 1. Problem

### What is wrong

The E2E gate can pass although most tests never ran. This was found in the review of PR #20 and reproduced with Playwright 1.49.1.

1. In serial mode, a known failure stops the tests after it. Playwright reports those as skipped, and the gate passes with `passed: 0  skipped: 2  known: 1  NEW: 0`. The same happens when a setup project with a known failure stops the projects that depend on it.
2. When no tests ran, the exit code of the test command is not printed.
3. With `playwright ...; ./verify.sh`, a failure of `verify.sh` is accepted when Playwright had a known failure.

### What changes

A test that should have run but did not makes the gate fail. An intentional `test.skip` is still accepted.

### Causes

- `check_failures.py` counts every test with the status `skipped` in the same way, and ignores `expectedStatus`.
- The "no tests ran" message does not include the command's exit code.
- The documentation does not say that `FACTORY_E2E_CMD` must be a single Playwright run.

## 2. Solution proposed

### Description

The script separates intentional skips from tests that did not run. It lists the tests that did not run and exits with a non-zero code when there are any.

### Validation criteria

- [ ] A known failure that stops later serial tests makes the gate fail and lists the tests that did not run.
- [ ] A known failure in a setup project makes the gate fail when dependent tests did not run.
- [ ] A run with an intentional `test.skip` and otherwise passing tests is accepted.
- [ ] A run whose only problem is a known failure, with every other test run, is accepted.
- [ ] The command's exit code is printed when no tests ran.

## 3. Implementation plan

1. In `check_failures.py`, count a test with the status `skipped` as "did not run" when its `expectedStatus` is not `skipped`.
2. Print these tests and exit with code 1 when there are any.
3. Print the command's exit code in the "no tests ran" message.
4. State in the example configuration and the skill documentation that `FACTORY_E2E_CMD` must be a single Playwright run.

## 4. Testing strategy

#### Manual testing

Run this in a disposable test repository, never in production.

1. Add three serial tests, list the first as a known failure, and run `wt_e2e.sh <id>`.
   - Pass: the gate fails and lists the two tests that did not run.
   - Fail: the gate exits with 0.

#### Unit tests

- `tests/test_check_failures.py`, skipped test that was expected to pass: exit code 1.
- `tests/test_check_failures.py`, intentional skip: exit code 0.
- `tests/test_check_failures.py`, no tests and command exit code 7: the code is printed.

#### Integration tests

- `tests/test_wt_e2e_playwright.sh`, real Playwright with serial tests, a setup project, and an intentional skip.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
