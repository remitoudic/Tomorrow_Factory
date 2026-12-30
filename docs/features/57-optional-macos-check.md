---
title: Stop waiting macOS checks from blocking a merge
type: bug
---

## 1. Problem

### What is wrong

The check `validate-macos` is required for a merge into `main`. GitHub often has no free macOS machine and then cancels the check after 15 minutes. The pull request stays blocked although no test failed. `ship_pr.sh` blocks in the same case, because it waits for every CI run.

### What changes

A macOS check that is waiting or never got a machine no longer blocks a merge. A macOS check that really failed still blocks `ship_pr.sh`, and it is visible on the pull request.

### Causes

- The ruleset "Protect main" lists `validate-macos` as required.
- Both checks are in one workflow, and `ship_pr.sh` has no way to know that a workflow is only for information.

## 2. Solution proposed

### Description

The macOS check gets its own workflow, "macOS compatibility". Only `validate` stays required. A new setting, `FACTORY_OPTIONAL_WORKFLOWS`, names workflows that `ship_pr.sh` does not wait for. Without the setting, `ship_pr.sh` works as before.

### Validation criteria

- [ ] Pull requests still show both checks, and only `validate` is required.
- [ ] With the setting, `ship_pr.sh` passes when the named workflow is waiting, running, or cancelled, and says so.
- [ ] With the setting, `ship_pr.sh` blocks when the named workflow failed.
- [ ] An optional workflow alone does not count as passed CI.
- [ ] Without the setting, a waiting or cancelled workflow still blocks.
- [ ] The setting does not affect other workflows.

## 3. Implementation plan

1. Move the job `validate-macos` to `.github/workflows/macos-check.yml`.
2. Read `FACTORY_OPTIONAL_WORKFLOWS`, a list separated by commas, in `ship_pr.sh`. Leave unfinished and cancelled results of these workflows out of the CI gate.
3. Describe the setting in `factory.config.example.env` and in `SKILL.md` of `/issue-shipping`.
4. Remove `validate-macos` from the required checks in the ruleset.

## 4. Testing strategy

#### Manual testing

Run steps 1 and 2 in a disposable test repository with a simulated GitHub.

1. Set `FACTORY_OPTIONAL_WORKFLOWS="macOS compatibility"`, let that check wait, and run `ship_pr.sh 1 --dry-run`.
   - Pass: The CI gate is open and names the check that it did not wait for.
   - Fail: The gate blocks.
2. Let the same check fail and run it again.
   - Pass: The gate blocks and names the check.
   - Fail: The gate is open.
3. Open a pull request on GitHub and look at the merge box when `validate` has passed and `validate-macos` is waiting.
   - Pass: Merging is possible.
   - Fail: Merging is blocked.

#### Unit tests

Not applicable: the CI gate is tested as a whole.

#### Integration tests

- `tests/test_ship_checks.sh`: waiting, running, cancelled, and failed optional workflows, with and without the setting.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
