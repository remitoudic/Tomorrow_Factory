---
name: issue-implementation
description: >-
  Implement a feature from a docs/features markdown file on a feature branch in
  its own dedicated git worktree (so several coding agents can work in parallel),
  run its tests, then always commit, push, and open a pull request in that
  same run. After that, verify there are no merge conflicts; if conflicts
  exist, resolve them, commit, and push the fixes. Do not wait for a second
  request. No AI/agent attribution. Always end with a reminder to delete the
  worktree after the PR is merged. Use when the user asks to implement a feature,
  follow a feature description, or run issue-implementation.
---

# Issue Implementation

Use this skill when the user names a specification file in `${FACTORY_SPEC_DIR:-docs/features}/` or asks to implement a feature from its description.

Load project-specific commands and worktree settings from `factory.config.env` (see `factory.config.example.env` at the factory root) before executing stack or test commands.

## 1. Read the Description

Read the feature file before editing. Implement **What changes**, the validation criteria, and the implementation plan. Do not add behavior the file does not state.

If **Open choices** is present, stop and ask. Do not pick a reading.

## 2. Create a Dedicated Worktree and Branch

Every implementation runs in its own git worktree, never in the main checkout. Several coding agents can then work on different issues at the same time without switching branches under each other.

The branch is `feat/<id>-<short-title>` (or `fix/<id>-<short-title>` for `type: bug`, via `--prefix fix`). `<id>` is the feature or issue number in the filename. `<short-title>` is a lowercase kebab-case slug from the file title. The worktree sits at `${FACTORY_WORKTREE_ROOT:-..}/${FACTORY_WORKTREE_PREFIX:-wt}-<id>`:

- If the worktree or branch already exists, reuse it (`git worktree list`).
- Run every edit, test, `git`, and `gh` command for this feature inside the worktree. Never run `git checkout` in the main checkout, and never touch another feature's worktree.
- Create the worktree and its isolated stack in one step using the factory worktree helper:
  ```bash
  skills/04-ship/issue-solving/scripts/wt_up.sh <id> <short-title> [--prefix fix]
  source "${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}/<id>/env"
  ```
  `wt_up.sh` provisions an isolated git worktree, reserves free ports for it, starts the stack in its own Compose project, and prints `READY` once the app responds. A restart keeps the same ports.

**Feature description in PR diff:** Ensure that the specification file `${FACTORY_SPEC_DIR:-docs/features}/<id>-<short-title>.md` is committed to this feature branch and included in the PR diff. If the specification file was drafted earlier, make sure any updates, implementation details, or resolved decisions are committed on the branch so it appears in `git diff origin/${FACTORY_DEFAULT_BRANCH:-main}`.

If the worktree has changes that are not part of this feature, stop and ask.

## 3. Implement

Change only what the description requires. Follow the repository's existing patterns and conventions.

## 4. Test

The feature file's testing strategy is a test a person can follow in the running product. Follow those steps against the isolated worktree stack (`$BASE_URL`, `$BACKEND_URL`), and stop it with `wt_down.sh <id>` when done.

If that section has no steps a person can follow, stop and ask. Selectors, element ids, and an instruction to add a scenario are not manual steps.

If the same section names a unit, integration, or end-to-end file, run that file as well. Never run tests against production.

If the backend does not auto-reload in your stack, run `wt_up.sh <id> --restart` after changing backend/worker code (use `--reset-db` instead if a migration changed; it deletes the worktree's data by running `FACTORY_DB_RESET_CMD`).

Run lint, backend, and frontend checks safely against the worktree's isolated environment via `wt_test.sh <id>` (which dispatches `$FACTORY_LINT_CMD`, `$FACTORY_BACKEND_TEST_CMD`, and `$FACTORY_FRONTEND_TEST_CMD`).

E2E is mandatory, not optional. For every user-visible change, write or update a Playwright (or configured E2E) spec `tests/e2e/issue_<issue-id>_<slug>.spec.ts` covering the validation criteria, commit it in the same PR, and run it against the worktree's stack with:
```bash
skills/04-ship/issue-solving/scripts/wt_e2e.sh <id> --spec issue_<issue-id>_<slug>.spec.ts [--mobile]
```
Do not run a shared-stack global E2E script from inside an isolated worktree if it restarts the main checkout's containers. If the change has no user-visible effect, state `Not applicable:` and why in the spec and PR instead of skipping silently.

If a required test fails, fix the implementation and re-run that test. Do not commit while a required test is failing.

## 5. Commit, Push, and Open a Pull Request

Do this in the same run as `/issue-implementation`, as soon as the required tests pass. Always commit, push, and open the pull request without waiting for another request.

If a required test is still failing, do not commit.

Before committing, run preflight checks and confirm it passes:
```bash
skills/04-ship/issue-solving/scripts/wt_preflight.sh <id> --fix
```
After opening the PR, run it again with `--pr <pr-number>`.

The commit and PR author is the human user only. Never add `Co-authored-by:` or `Signed-off-by:` trailers for any AI/agent and never add agent footers or "Generated by" notices in commits or pull request bodies.

Pass the pull request body explicitly with `gh pr create --body`. Never include auto-closing keywords (`Closes #`, `Fixes #`, `Resolves #`, etc.) in commit messages or PR descriptions — use `Reference: Issue #<id>` instead. Never change the status of any GitHub issue (issues must only be closed manually by the user). After committing, verify `git log -1 --format=%B`. After opening the PR, verify `gh pr view --json body`. Remove any AI/agent trailer or footer before sharing the URL.

## 6. Verify and Resolve Merge Conflicts

Immediately after opening or updating the pull request, check for merge conflicts:

1. Check the PR mergeability status:
   ```bash
   gh pr view <number-or-branch> --json mergeable
   ```
2. If `mergeable` is `CONFLICTING` or if `${FACTORY_DEFAULT_BRANCH:-main}` has new commits:
   - Fetch the latest commits from the default branch:
     ```bash
     git fetch origin "${FACTORY_DEFAULT_BRANCH:-main}"
     ```
   - Rebase the feature branch onto `origin/${FACTORY_DEFAULT_BRANCH:-main}`:
     ```bash
     git rebase "origin/${FACTORY_DEFAULT_BRANCH:-main}"
     ```
   - Resolve any merge conflicts cleanly, preserving functionality.
   - Re-run required tests to verify the rebased branch passes all checks.
   - Push the rebased branch (`git push --force-with-lease origin <branch>`).
   - Re-check `gh pr view <number-or-branch> --json mergeable` to confirm `MERGEABLE`.

## 7. Remind the User to Delete the Worktree

End every run with this reminder, and repeat it whenever the user says the pull request is merged:

```markdown
> **Reminder:** after PR [#<pr-number>](<pr-url>) is merged, delete the worktree:
> `skills/04-ship/issue-solving/scripts/wt_down.sh <id> --purge`
> `git worktree remove <worktree-path>` (add `--force` if it still holds uncommitted test artefacts)
> `git branch -D feat/<id>-<short-title>` (or `fix/<id>-<short-title>`)
> Cleanup helper: `skills/02-build/clean-wt/scripts/clean_wt.sh --apply` (`--dry-run` to preview)
```

Never delete the worktree before the pull request is merged, and never without the user's go-ahead.
