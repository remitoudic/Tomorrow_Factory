---
name: clean-wt
description: >-
  Remove git worktrees whose branch or pull request is already merged into the
  default branch, along with leftover worktree state caches, local branches, and
  optional stack containers. Fail-closed: never removes the main checkout,
  open PRs, or worktrees with uncommitted product edits. Use when the user runs
  /clean-wt or /clean_wt, asks to clean worktrees, or wants to prune merged
  feature environments.
---

# Clean Merged Worktrees (`clean-wt`)

Safely remove local feature worktrees whose pull request or branch is already merged into `${FACTORY_DEFAULT_BRANCH:-main}`, plus any ephemeral state directories and merged local branches created for them.

Configuration is loaded from `factory.config.env` (see `factory.config.example.env`) using `FACTORY_DEFAULT_BRANCH`, `FACTORY_WORKTREE_ROOT`, `FACTORY_WORKTREE_PREFIX`, `FACTORY_STATE_ROOT`, and optional `FACTORY_WT_DOWN_SCRIPT` / `FACTORY_COMPOSE_PROJECT`.

## Safety Rules (What Stays)

Never remove:
- The main repository checkout
- A worktree whose pull request is still **OPEN**
- A worktree whose branch has not been merged into `origin/${FACTORY_DEFAULT_BRANCH:-main}`
- A worktree with commits added after its pull request was merged
- A worktree with no commits of its own yet, unless its ID is passed explicitly (for example `clean_wt.sh --apply e2e`)
- A worktree with uncommitted **product** changes (anything outside test reports, logs, and local `.env` artefacts)
- Local branches that do not belong to a merged worktree being cleaned

A dirty worktree that holds only test artefacts (`tests/e2e/test-results/`, `playwright-report/`, `reports/`, `screenshots/`, `*.log`, `.env`) is safe to force-remove once its PR is merged.

## Usage

1. **Preview first (`--dry-run` is the default safe mode):**
   ```bash
   skills/02-build/clean-wt/scripts/clean_wt.sh --dry-run
   ```
2. **Apply cleanup after reviewing the plan:**
   ```bash
   skills/02-build/clean-wt/scripts/clean_wt.sh --apply
   ```
3. **Target specific worktree IDs or a specific repo:**
   ```bash
   skills/02-build/clean-wt/scripts/clean_wt.sh --apply 523 e2e
   skills/02-build/clean-wt/scripts/clean_wt.sh --repo /path/to/repo --dry-run
   ```

If `FACTORY_COMPOSE_PROJECT` is configured and a running container is bind-mounted on a worktree scheduled for removal, `clean_wt.sh` rebuilds the shared stack from the main checkout **before** deleting that worktree.

## Report Format

Summarize for the user:
- Each worktree removed (path, branch, and PR number if available)
- Each state directory or stack resource cleaned
- Whether any shared Docker Compose stack was rebuilt from the main checkout
- Each worktree kept and why (`PR still open`, `uncommitted product changes`, `not merged`)
- Remaining `git worktree list`

If a worktree is kept because of uncommitted product changes, show `git -C <worktree> status` and stop without force-removing it.
