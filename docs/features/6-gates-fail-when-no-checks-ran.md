---
title: Stop release gates passing when no checks ran
type: bug
---

## 1. Problem

### What is wrong

Two gates treat "nothing was checked" as "everything passed":

- `ship_pr.sh` prints `CI checks green` when the PR has no checks at all. The same happens just after a push, before GitHub has registered any checks. The script's `jq` filter was run on an empty check list and returned an empty string, which the script reads as success.
- `wt_test.sh` prints `TESTS OK` and exits `0` when no lint or test command is configured (reproduced).

### What changes

A gate reports success only when at least one check ran and passed. Otherwise it says that nothing was checked.

### Causes

`ship_pr.sh` lists only checks that are not successful, so an empty list looks the same as all green. `wt_test.sh` skips unset commands without counting how many ran.

## 2. Solution proposed

### Description

The CI gate first counts the PR's checks. The test script counts the commands it ran and prints that number.

### Validation criteria

- [ ] For a PR with no checks, `ship_pr.sh --dry-run` fails the `CHECKS` gate and asks for a CI workflow.
- [ ] For a PR whose checks were all skipped, the CI gate fails.
- [ ] For a PR with at least one check, all successful, the CI gate passes.
- [ ] With no commands configured, `wt_test.sh <id>` exits non-zero and says that no checks are configured.
- [ ] `wt_test.sh <id> --lint` with no lint command configured exits non-zero.
- [ ] With only a lint command configured, `wt_test.sh <id>` runs it, names the skipped checks, and exits `0` when lint passes.

## 3. Implementation plan

1. In `ship_pr.sh`, read the number of entries in `statusCheckRollup` before looking for unsuccessful ones.
2. When there are none, wait briefly for checks to register, then fail the gate and ask for a CI workflow. Also require at least one successful check, because skipped checks prove nothing.
3. In `wt_test.sh`, count executed commands, print the skipped ones, and exit non-zero when the count is zero.
4. Document the behavior in `issue-shipping/SKILL.md` and `factory.config.example.env`.

```mermaid
flowchart TD
    A["Read PR checks"] --> B{"Any checks?"}
    B -->|"Yes"| C{"All successful?"}
    C -->|"Yes"| P["Gate passes"]
    C -->|"No"| F["Gate fails"]
    B -->|"No, after waiting"| O["Gate fails: create a CI workflow first"]
```

**Decision:** `ship_pr.sh` always blocks a PR without CI, and there is no setting to skip this. A CI workflow must be created for the project first and must pass on the PR before the merge.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Open a PR in a test repository without CI and run `ship_pr.sh <id> --dry-run`.
   - Pass: The output says that no CI checks were found.
   - Fail: The output says `CI checks green`.
2. Remove the lint and test commands from `factory.config.env` and run `wt_test.sh <id>`.
   - Pass: It fails and says no checks are configured.
   - Fail: It prints `TESTS OK`.

#### Unit tests

- `tests/test_wt_test.sh`: zero commands exits non-zero.
- `tests/test_wt_test.sh`: `--lint` without a lint command exits non-zero.
- `tests/test_wt_test.sh`: one passing command exits `0` and lists the skipped checks.

#### Integration tests

- Fake `gh` returning an empty `statusCheckRollup`: the gate does not report green.
- Fake `gh` returning one successful check: the gate passes.
- Fake `gh` returning only skipped checks: the gate fails.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
