---
title: Make the --repo option select the requested repository
type: bug
---

## 1. Problem

### What is wrong

`--repo <path>` is silently ignored by the `wt_*` scripts and `ship_pr.sh`. Reproduced: running `wt_state.sh 1 --repo B` from repository A reports on repository A.

The most serious case is `ship_pr.sh <id> --repo B`. It checks, and can merge, the PR for that issue number in the current repository instead of B.

### What changes

`--repo` always wins over the current directory, and the named repository's `factory.config.env` is the one that applies.

### Causes

`wt_lib.sh` calls `load_env` when it is sourced, before arguments are parsed. That call exports `FACTORY_MAIN_REPO` and the other settings from the current directory. The later `load_env "$REPO_ARG"` keeps values that are already set (`${FACTORY_MAIN_REPO:-$repo_dir}` in `scripts/factory_env.sh`), so it changes nothing.

## 2. Solution proposed

### Description

Each script reads its arguments first, then loads the environment once for the chosen repository. Without `--repo`, the current directory is used as today.

### Validation criteria

- [ ] From repository A, `wt_state.sh 1 --repo B` prints `repo:` with the path of B.
- [ ] From repository A, `ship_pr.sh <id> --repo B --dry-run` evaluates the PR in B.
- [ ] When A and B set different values for `FACTORY_DEFAULT_BRANCH`, `--repo B` uses B's value.
- [ ] A setting exported by the user before the script starts still overrides the config file.
- [ ] A `--repo` path that does not exist stops the script with an error.

## 3. Implementation plan

1. Remove the `load_env` call that runs when `wt_lib.sh` is sourced. Replace it with a `wt_init <repo>` function that loads the environment and sets `MAIN`, `STATE_ROOT`, and `PARENT`.
2. Call `wt_init "$REPO_ARG"` after argument parsing in all `wt_*` scripts and `ship_pr.sh`, replacing the block that is repeated in each of them.
3. Let an explicit `--repo` override `FACTORY_MAIN_REPO`, and fail when the path is missing.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. From repository A, run `wt_state.sh 1 --repo <path to B>`.
   - Pass: The first line shows the path of B.
   - Fail: The first line shows the path of A.
2. From repository A, run `ship_pr.sh <id> --repo <path to B> --dry-run`, using an issue with an open PR in B.
   - Pass: The gate summary shows the PR URL from B.
   - Fail: It shows a PR from A, or says no branch was found.

#### Unit tests

- `tests/test_wt_lib.sh`: `wt_init` with an explicit path sets `MAIN` to that path.
- `tests/test_wt_lib.sh`: a missing path exits non-zero.
- `tests/test_wt_lib.sh`: a variable exported beforehand is preserved.

#### Integration tests

- Two temporary repositories with different `factory.config.env` files: each `wt_*` script run from A with `--repo B` uses B's path and settings.
- Fake `gh` plus two repositories: `ship_pr.sh --repo B --dry-run` queries from inside B.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
