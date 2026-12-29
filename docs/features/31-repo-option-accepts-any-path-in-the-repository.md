---
title: Use the right settings for every --repo path
type: bug
---

## 1. Problem

### What is wrong

`--repo` loads the right settings only for the path of the main checkout. This was found in the review of PR #19. Cases 1 to 3 were reproduced in throwaway repositories.

1. With the path of a worktree or subfolder, `factory.config.env` of the main checkout is ignored. In a repository whose default branch is `develop`, `ship_pr.sh` then no longer reports `base is not develop`, so this merge gate is skipped.
2. An inherited `FACTORY_CONFIG_FILE` wins over `--repo`, so the settings of another repository are used.
3. A symlinked path counts as a different repository, with a different parent folder and Compose project name.
4. The `env` file of a worktree exports `FACTORY_DEFAULT_BRANCH` and `FACTORY_SPEC_DIR`. A later `--repo` in the same shell uses those values.

### What changes

Every path inside a repository leads to the same main checkout and the same settings.

### Causes

- `factory_load_env` uses the given path as the main checkout without asking git, and keeps symlinks.
- `FACTORY_CONFIG_FILE` is read before the settings of the named repository.
- `wt_up.sh` writes two settings into the `env` file under their global names.

## 2. Solution proposed

### Description

The scripts ask git for the main checkout of the given path and resolve symlinks. With `--repo`, an inherited `FACTORY_CONFIG_FILE` is ignored with a warning. The `env` file names the repository its settings belong to, and any other repository ignores them.

### Validation criteria

- [ ] `--repo` with the main checkout, a worktree, a subfolder or a symlink gives the same main checkout, default branch and Compose project name.
- [ ] `ship_pr.sh --repo <worktree>` reports `base is not develop` in a repository whose default branch is `develop`.
- [ ] With `--repo`, an inherited `FACTORY_CONFIG_FILE` is ignored and a warning is printed.
- [ ] A path that is not inside a git repository stops with an error.
- [ ] Sourcing the `env` file of one worktree does not change the settings used by a later `--repo`.

## 3. Implementation plan

1. In `factory_env.sh`, find the main checkout with `git rev-parse --git-common-dir` and `pwd -P`, with and without `--repo`.
2. Do the same in the fallback functions of `wt_lib.sh` and `clean_wt.sh`.
3. Ignore `FACTORY_CONFIG_FILE` when `--repo` is given, and print a warning.
4. Write the repository path as `FACTORY_ENV_REPO` into the `env` file. Drop the two exported settings when another repository is selected. They stay in the file, because the commands in the skills read them.

## 4. Testing strategy

#### Manual testing

Run this in a disposable test repository, never in production.

1. In a repository whose default branch is `develop`, run `ship_pr.sh <id> --repo <worktree> --dry-run` for a PR based on `main`.
   - Pass: the output contains `base is not develop`.
   - Fail: this line is missing.

#### Unit tests

- `tests/test_repo_option.sh`, main checkout, worktree, subfolder and symlink: identical settings.
- `tests/test_repo_option.sh`, inherited `FACTORY_CONFIG_FILE`: ignored with a warning.
- `tests/test_repo_option.sh`, folder outside git: error.

#### Integration tests

- Two temporary repositories with different default branches: after sourcing the `env` file of the first, `--repo` with the second uses the settings of the second.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
