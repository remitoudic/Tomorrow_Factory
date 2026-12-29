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
- A worktree whose pull request was merged into another branch than the default one
- A worktree with commits added after its pull request was merged
- A worktree with no commits of its own yet, even if a merged pull request has the same branch name (it can be an older one), unless its ID is passed explicitly (for example `clean_wt.sh --apply e2e`). This includes branches merged by fast-forward, which look the same
- A worktree with uncommitted **product** changes (any change to a tracked file, and any untracked file that is not a test report, a log, or `.env`)
- A worktree that is locked, contains git submodules, or holds another git repository (outside `node_modules`)
- Local branches that do not belong to a merged worktree being cleaned

A dirty worktree that holds only **untracked** test artefacts (`tests/e2e/test-results/`, `playwright-report/`, `reports/`, `screenshots/`, `*.log`, `.env`) is safe to force-remove once its PR is merged.

A custom `FACTORY_WT_DOWN_SCRIPT` is called with the ID only, not with `--purge`, because the removal can still be stopped afterwards.

Files that `.gitignore` excludes, such as `.env.local`, are deleted with a merged worktree without a warning. Copy the ones you want to keep first.

Only the state of the current repository is cleaned, in `${FACTORY_STATE_ROOT}/<repository name>-<checksum>/<id>`. Folders of the old layout, `${FACTORY_STATE_ROOT}/<id>`, are moved there when a script first uses an existing worktree, and are never deleted. Remove the others by hand.

## Usage

1. **Preview first (`--dry-run` is the default safe mode):**
   ```bash
   factory clean-wt --dry-run
   ```
2. **Apply cleanup after reviewing the plan:**
   ```bash
   factory clean-wt --apply
   ```
3. **Target specific worktree IDs or a specific repo:**
   ```bash
   factory clean-wt --apply 523 e2e
   factory clean-wt --repo /path/to/repo --dry-run
   ```

If `FACTORY_COMPOSE_PROJECT` is configured and a running container is bind-mounted on a worktree scheduled for removal, `clean_wt.sh` rebuilds the shared stack from the main checkout **before** deleting that worktree.

With `--apply`, each worktree is checked again just before it is removed. If it changed in the meantime, its stack cannot be stopped, or git refuses to remove it, the worktree, its branch, and its state folder stay (its stack may already be stopped), and the script exits with code 1. Never remove such a worktree with `--force` yourself: show the user what is in it.

## Report Format

Summarize for the user:
- Each worktree removed (path, branch, and PR number if available)
- Each state directory or stack resource cleaned
- Whether any shared Docker Compose stack was rebuilt from the main checkout
- Each worktree kept and why (`PR still open`, `uncommitted product changes`, `not merged`)
- Remaining `git worktree list`

If a worktree is kept because of uncommitted product changes, show `git -C <worktree> status` and stop without force-removing it.
