---
name: issue-solving
argument-hint: <issue-number>
description: >-
  End-to-end autonomous resolution of a GitHub issue combining /issue-description,
  /issue-implementation, /issue-review, and /issue-testing. Writes the feature specification in
  docs/features/, creates an isolated worktree branch, implements the code, runs
  automated tests, opens a pull request, verifies mergeability, has the change
  reviewed by independent AI tools, executes manual
  verification checks with screenshots and PDF generation, and posts the report
  on the GitHub issue. Logs progress at every phase.
---

# Issue Solving (`issue-solving`)

Take one GitHub issue from problem statement to a verified pull request with screenshot proof on the issue. Combines `/issue-description`, `/issue-implementation`, `/issue-review`, and `/issue-testing`.

All project-specific paths, branches, and test commands come from `factory.config.env` (see `factory.config.example.env`). Ensure `sync_skills.sh` has been run so `factory` is installed on `PATH` (default `~/.local/bin/factory`).

## 0. Issue Selection & Resume Detection

- **If no issue number is given:** run `gh issue list --state open` and `git worktree list`, then ask in one line which issue to take (prioritizing open issues without an active worktree). Never guess an issue.
- **Always inspect state first:**
  ```bash
  factory wt-state <id>
  ```
  `wt_state.sh` prints `NEXT=<phase1|phase2-implement|phase2-pr|phase2-review|phase3|phase3-push|phase3-post|done>` so resumed runs pick up at the first missing deliverable:
  - `phase1`: start at Phase 1.
  - `phase2-implement` / `phase2-pr`: spec exists; implement or finish tests and open the PR.
  - `phase2-review`: PR exists, but its current code has no posted review; run `/issue-review`.
  - `phase3`: PR exists; run manual checks, commit report, and post comment.
  - `phase3-push`: report committed locally; push and run `post_report.sh`.
  - `phase3-post`: report pushed; run `post_report.sh`.
  - `done`: all deliverables exist (for review feedback on an open PR, follow **Follow-up round**).
- Post the launch roadmap from `$(factory path)/skills/04-ship/issue-solving/references/templates.md` with the detected resume state.

## Mandatory Deliverables

A run is complete only when all four exist (never push directly to `${FACTORY_DEFAULT_BRANCH:-main}` or `production`):

1. **Pull request** from `feat/<id>-<short-title>` (or `fix/<id>-<short-title>`). Diff includes `${FACTORY_SPEC_DIR:-docs/features}/<id>-<slug>.md`, implementation, unit/integration tests, and a passing E2E spec `tests/e2e/issue_<id>_<slug>.spec.ts` (unless marked `Not applicable:` with reason).
2. **Verification report** committed and pushed to the feature branch in `docs/testing/issue_<id>_manual_checks/`: `issue-<id>.pdf`, screenshots (`step*.png`), and `report.md`. Scratch files (`cases.json`, `pages.json`, `*.png.txt`, `failure.*`) stay in `$WT_LOG_DIR`, never in git.
3. **GitHub issue comment** containing `report.md` and attached screenshots normalized to `width="420"` (desktop) / `width="390"` (mobile) via `post_report.sh`.
4. **Independent review** of the current code, posted on the pull request by `/issue-review`.

If any manual check fails in Phase 3, commit and push the failed report to the branch, **skip posting the issue comment**, and report the failure. Never email reports or alter GitHub issue open/closed status.

## Worktree & Isolated Stack

Every task runs in `${FACTORY_WORKTREE_ROOT:-..}/${FACTORY_WORKTREE_PREFIX:-wt}-<id>`, never in the main checkout:

```bash
factory wt-up <id> <short-title> --worktree-only [--prefix fix]   # Phase 1
factory wt-up <id> [<short-title>] [--prefix fix]                # Phase 2+
source "$(factory wt-env <id>)"
```

- `--worktree-only`: creates/reuses the worktree and symlinks `node_modules` if present without starting services.
- `--restart`: restarts the worktree stack after backend/worker edits.
- `--reset-db`: runs `FACTORY_DB_RESET_CMD`, which deletes the worktree's data, and starts the stack again.
- Ports are reserved per worktree and kept across restarts. Always use `$BASE_URL` and `$BACKEND_URL` from the `env` file, never a fixed address. The file also sets `COMPOSE_PROJECT_NAME`, so `docker compose` commands reach only this worktree's stack. Unset `APP_PORT`, `BACKEND_PORT`, and `COMPOSE_PROJECT_NAME` before you run commands in the main checkout.
- `factory wt-down <id>`: stops the worktree stack and restores any other-issue `docs/testing/` files modified during E2E runs (`--purge` also deletes the worktree's state folder).

## Phase 1: Description (`/issue-description`)

1. Inspect `gh issue view <id> --json title,body,comments` and linked docs/code. Separate stated facts from `Inferred:` causes and redact secrets/PII.
2. Write `${FACTORY_SPEC_DIR:-docs/features}/<id>-<slug>.md` **inside the worktree** following the 4-section contract (`1. Problem`, `2. Solution proposed`, `3. Implementation plan`, `4. Testing strategy` with `Manual testing`, `Unit tests`, `Integration tests`, `End-to-end tests`).
3. If **Open choices** exist, post the pause template and stop. Otherwise post `Phase 1 Complete` and continue.

## Phase 2: Implementation & Pull Request (`/issue-implementation`)

1. Start the isolated stack (`factory wt-up <id>` and source its `env` file). Implement strictly what the specification defines.
2. Run lint and unit/integration checks:
   ```bash
   factory wt-test <id>
   ```
3. Write and run the mandatory E2E spec (`tests/e2e/issue_<id>_<slug>.spec.ts`), or mark `#### End-to-end tests` as `Not applicable:` with a reason:
   ```bash
   factory wt-e2e <id> --spec issue_<id>_<slug>.spec.ts
   ```
   `wt_e2e.sh` executes `$FACTORY_E2E_CMD` with JSON output, restores other-issue `docs/testing/` changes, and runs `check_failures.py` against `$(factory path)/skills/04-ship/issue-solving/references/known_failures.txt`. It exits 0 only when this run wrote results, `NEW: 0`, `not run: 0`, and known failures explain a failed command. `$FACTORY_E2E_CMD` must be a single Playwright run with the JSON reporter (`--reporter=line,json`). A test that never started counts as `not run`; an intentional `test.skip` does not.
4. Run preflight checks before committing and after opening the PR:
   ```bash
   factory wt-preflight <id> --fix
   git push -u origin <branch>
   gh pr create --title "feat(<scope>): <summary>" --body "## Summary\n...\n\nReference: Issue #<id>"
   factory wt-preflight <id> --pr <pr-number>
   ```
   Zero AI/agent trailers and zero auto-closing keywords (`Closes`/`Fixes`/`Resolves`).
5. Verify `gh pr view --json mergeable`; rebase onto `origin/${FACTORY_DEFAULT_BRANCH:-main}`, re-test, and `--force-with-lease` if behind or `CONFLICTING`.
6. **Independent review:** follow `/issue-review` (`$(factory path)/skills/03-verify/issue-review/SKILL.md`) until its result is posted on the PR. Do this before Phase 3, so that the manual checks run on the reviewed code. Then post `Phase 2 Complete`.

## Phase 3: Visual Testing & Reporting (`/issue-testing`)

1. Prepare and run `#### Manual testing` steps against `$BASE_URL` (using `$(factory path)/skills/03-verify/issue-testing/scripts/ui_checks.template.mjs`), saving screenshots in `docs/testing/issue_<id>_manual_checks/` and `pages.json` in `$WT_LOG_DIR`.
2. Judge each screenshot, fill in `Passed.` / `Failed.` notes in `$WT_LOG_DIR/pages.json`, and build the PDF + `report.md`:
   ```bash
   factory build-pdf \
     --write-report "docs/testing/issue_<id>_manual_checks/report.md" \
     < "$WT_LOG_DIR/pages.json"
   ```
3. Run `factory wt-preflight <id>`, commit `docs/testing/issue_<id>_manual_checks/`, and push.
4. If all steps passed, post the issue comment via bash:
   ```bash
   factory post-report <id> "docs/testing/issue_<id>_manual_checks"
   ```
   If any step failed, skip `factory post-report`, run `factory wt-down <id>`, and post `Phase 3 Failed`.
5. Run `factory wt-down <id>` and post `Phase 3 Complete` plus the cleanup reminder.

## Follow-Up Round (Review Feedback on an Open PR)

1. Restart the worktree stack (`wt_up.sh <id> --restart`), apply fixes in the worktree, and update the spec if behavior changed.
2. Re-run `wt_test.sh`, `wt_e2e.sh`, and `wt_preflight.sh <id> --fix`, then commit and push.
3. If the code changed, run `/issue-review` again and post the new result.
4. Re-run affected manual checks, rebuild the PDF + `report.md`, commit, push, and run `post_report.sh <id> <outDir> --update`.

## Worktree Cleanup Reminder

Always end with this reminder (never delete a worktree before its PR is merged):

```markdown
> **Reminder:** after PR [#<pr-number>](<pr-url>) is merged, clean up:
> `factory wt-down <id> --purge`
> `git worktree remove <worktree-path>`
> `git branch -D feat/<id>-<short-title>`
> Or run: `factory clean-wt --apply` (`--dry-run` to preview)
```
