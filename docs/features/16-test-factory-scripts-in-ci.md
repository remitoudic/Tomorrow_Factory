---
title: Test the factory's own scripts in CI
type: feature
---

## 1. Problem

### What is wrong

The factory has 18 shell and Python scripts, including ones that merge PRs and delete branches, but no automated tests. CI checks only that the scripts parse, that a first-time sync works, and that the manifest's paths exist.

The bugs found in this review passed CI. For example, `--repo` is ignored, and the E2E gate accepts old results.

Smaller gaps in the workflow:

- A skill that is missing from `factory.manifest.yaml` is not reported.
- Aliases are kept in both `.sync-aliases` and the manifest, and nothing compares them.
- CI runs on Linux only, although the scripts promise to work with the older bash 3.2 on macOS.
- The workflow does not limit its token permissions.

### What changes

Each pull request runs behavior tests, a shell linter, and consistency checks on Linux and macOS.

### Causes

The repository has no `tests/` folder and the workflow has no test step.

## 2. Solution proposed

### Description

A contributor runs one command locally to get the same result as CI. Tests use temporary repositories and a fake `gh`, so they never touch real projects.

### Validation criteria

- [ ] One documented command runs all tests locally.
- [ ] CI runs that command on Linux and macOS, using bash 3.2 on macOS.
- [ ] CI fails when ShellCheck reports a warning or an error.
- [ ] CI fails when a skill or alias differs between disk, the manifest, and `.sync-aliases`.
- [ ] The tests cover removal in `clean_wt.sh`, repository selection, the E2E gate, and the merge gates in `ship_pr.sh`.
- [ ] The workflow declares read-only permissions.

## 3. Implementation plan

1. Create `tests/` with a runner, a helper that builds temporary repositories, and a fake `gh`.
2. Add tests for `clean_wt.sh`, `wt_lib.sh`, `wt_e2e.sh`, and `ship_pr.sh --dry-run`.
3. Add ShellCheck, and fix or explain its current warnings.
4. Compare skills and aliases in both directions.
5. Add a macOS job and `permissions: contents: read` to the workflow.
6. Document the test command in the README.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Follow the README to run the tests on a fresh clone.
   - Pass: All tests run and a summary is shown.
   - Fail: A step is missing or needs access to a real repository.
2. Open a test PR that adds a skill folder but not its manifest entry.
   - Pass: CI fails and names the skill.
   - Fail: CI passes.

#### Unit tests

- `tests/test_check_failures.py`: known, new, flaky, and missing results give the documented exit codes.
- `tests/test_manifest.py`: a skill or alias missing on either side is reported.
- `tests/test_wt_lib.sh`: branch lookup finds each supported prefix.

#### Integration tests

- Temporary repositories plus a fake `gh`: `clean_wt.sh`, `wt_e2e.sh`, and repository selection behave as documented.
- Fake `gh` with one failing gate at a time: `ship_pr.sh --dry-run` exits `1` and names the gate.
- Workflow run on a PR: the Linux and macOS jobs both pass, ShellCheck is included, and the token is read-only.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
