---
title: Fail the E2E gate when tests did not run
type: bug
---

## 1. Problem

### What is wrong

`wt_e2e.sh` can report success when the tests never ran. Reproduced: with a passing `results.json` left from an earlier run and `FACTORY_E2E_CMD=false`, the script prints `passed: 1 ... NEW: 0` and exits `0`.

Two related problems:

- The test command's own exit code is ignored whenever a results file exists.
- The default command, `npx playwright test`, does not request the JSON reporter. Unless the project enables it, no results file is written and `known_failures.txt` is never applied, although `issue-solving` says it is.

### What changes

The gate passes only on results produced by the current run.

### Causes

`wt_e2e.sh` does not delete `$SD/e2e/results.json` before running, and it exits with the status of `check_failures.py` alone. `PLAYWRIGHT_JSON_OUTPUT_NAME` only names the output file; it does not turn the JSON reporter on.

## 2. Solution proposed

### Description

The script deletes old results, runs the suite, and classifies the new results. If the command failed and the new results do not explain why, the gate fails.

### Validation criteria

- [ ] With an old passing `results.json` and a command that exits non-zero without writing results, `wt_e2e.sh` exits non-zero.
- [ ] When the command exits non-zero but the new results contain no failed test, `wt_e2e.sh` exits non-zero and prints the command's exit code.
- [ ] When every failure in the new results is listed in `known_failures.txt`, `wt_e2e.sh` exits `0`.
- [ ] With the example configuration and a standard Playwright project, a results file is written.
- [ ] When the command succeeds but writes no results file, the script exits non-zero and explains how to enable the JSON reporter.

## 3. Implementation plan

1. Delete `$JSON_OUT` before running the command.
2. Change the example `FACTORY_E2E_CMD` to include `--reporter=line,json`, and document that the reporter is required.
3. Combine both exit codes: a non-zero test command is accepted only when `check_failures.py` finds at least one known failure and no new ones.
4. Treat a missing results file as a failure with a clear message.

```mermaid
flowchart TD
    A["Delete old results"] --> B["Run the E2E command"]
    B --> C{"New results file?"}
    C -->|"No"| F["Fail"]
    C -->|"Yes"| D{"Any new failure?"}
    D -->|"Yes"| F
    D -->|"No"| E{"Command succeeded, or known failures explain it?"}
    E -->|"Yes"| P["Pass"]
    E -->|"No"| F
```

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Run `wt_e2e.sh <id>` once with passing tests. Then set `FACTORY_E2E_CMD=false` and run it again.
   - Pass: The second run fails and says no results were produced.
   - Fail: The second run prints the earlier totals and succeeds.

#### Unit tests

- `tests/test_wt_e2e.sh`: a command that fails without writing results exits non-zero.
- `tests/test_wt_e2e.sh`: a failing command with only known failures exits `0`.
- `tests/test_wt_e2e.sh`: a failing command with all tests passed exits non-zero.
- `tests/test_wt_e2e.sh`: a successful command with no results file exits non-zero and names the JSON reporter.

#### Integration tests

- Sample Playwright project plus the example `FACTORY_E2E_CMD`: `results.json` is created and `check_failures.py` reads it.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
