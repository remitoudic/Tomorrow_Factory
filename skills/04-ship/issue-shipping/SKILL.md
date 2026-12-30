---
name: issue-shipping
argument-hint: <issue-number>
description: >-
  Same end-to-end run as /issue-solving (spec, worktree, code, tests, pull
  request, independent review, manual checks, report on the GitHub issue), followed by gated
  squash-merge into the default branch and deployment monitoring. Merges only
  when every gate in ship_pr.sh passes. Use only when explicitly asked to solve
  and merge/ship an issue.
disable-model-invocation: true
---

# Issue Shipping (`issue-shipping`)

Runs `/issue-solving` through Phases 1–3, then adds **Phase 4: Merge & Deployment** using `ship_pr.sh`.

Settings (`FACTORY_DEFAULT_BRANCH`, `FACTORY_DEPLOY_WORKFLOW`, `FACTORY_PROD_HEALTH_URL`) come from `factory.config.env`. Ensure `sync_skills.sh` has been run so `factory` is on `PATH` (default `~/.local/bin/factory`).

## 1. Run `/issue-solving` First

Follow `issue-solving` (`SKILL.md`) completely across Phases 1–3 with these additions:
- **Explicit scope:** invoking `/issue-shipping` for an issue authorizes gated merge of **that issue's PR only** through `ship_pr.sh` — never direct pushes to `${FACTORY_DEFAULT_BRANCH:-main}`.
- **Roadmap:** append `- [ ] **Phase 4: Merge & Deployment**` to the launch roadmap.
- **Full-suite E2E gate:** the last full E2E run must report `NEW: 0` and `not run: 0`.
- **Independent review:** `/issue-review` must have a posted result for the current code. `ship_pr.sh` checks this. Code changes in Phase 4, for example after a merge conflict, need a new review.
- **Resuming:** if `wt_state.sh` prints `NEXT=done` with an open PR, start Phase 4 directly.

Stop before Phase 4 and leave the PR open if:
- Any test or manual verification step failed or was skipped
- Any **Open choice** or unconfirmed legal/billing/destructive-data migration remains
- A review finding with severity high, or an unmet criterion, is open and the user did not accept it
- The user requested to hold before merging

## 2. Phase 4: Gated Merge & Deployment

1. **Dry-run all gates first (no changes):**
   ```bash
   factory ship-pr <id> --dry-run
   ```
2. **Resolve any failing gate** (never bypass with manual `gh pr merge` or `--admin`):
   - `BEHIND`: rebase onto `origin/${FACTORY_DEFAULT_BRANCH:-main}`, restart worktree stack, re-run tests & E2E, push with `--force-with-lease`, and stop stack.
   - `CHECKS` with `no CI checks ran`: the project has no CI for pull requests. Create a workflow first (for example `.github/workflows/ci.yml`) that runs the configured lint and test commands on `pull_request`, push it to the PR branch, and let it pass. There is no setting to skip this gate.
     Deployment previews and other commit statuses do not count as CI.
   - Other `CHECKS` failures: fix failed checks, and wait for running checks and workflows. The script watches the checks for `FACTORY_CI_WAIT_SECONDS`, because GitHub registers them one by one after a push, and reads them again just before the merge. Workflows in `FACTORY_OPTIONAL_WORKFLOWS` only block when they fail. Never add a workflow there to get past the gate: that is the user's decision.
   - `DEPLOY_RUNNING`: wait for completion and re-run `--dry-run`.
   - `REVIEW` with `changes requested`: address them via the follow-up round in `/issue-solving`.
   - `REVIEW` with `could not read`: GitHub did not return the comments or the permission of a reviewer. Check the connection and `gh auth status`, then try again.
   - Other `REVIEW` failures: the current code has no independent review. Run `/issue-review` and post its result with a GitHub account that can write to the repository. Other accounts, and apps, do not count. There is no setting to skip this gate.
3. **Execute gated squash-merge & watch deployment:**
   ```bash
   factory ship-pr <id>
   ```
4. **Handle exit codes:**

   | Exit Code | Meaning | Next Action |
   |---|---|---|
   | `0` | Merged and deployment succeeded (or no deploy workflow) | Post `Phase 4 Complete` + cleanup reminder |
   | `1` | Gate failed; nothing merged | Fix failing gate (Step 2) or report |
   | `4` | Merged, deployment failed | Inspect `gh run view <run-id> --log-failed` and report immediately without auto-reverting |
   | `5` | Merged, deployment outcome unknown | Report run URL and ask user how to proceed |

Never change GitHub issue open/closed status or delete the worktree before confirmation.

## 3. Status Templates

```markdown
### Phase 4 Complete: Merged & Deployed
- **Pull Request:** [#<pr-number>](<pr-url>) squash-merged as `<sha>`
- **Deployment:** [succeeded](<run-url>) (or "no deploy workflow configured")

> **Reminder:** the PR is merged, clean up with:
> `factory clean-wt --apply <id>`
```

```markdown
### Not Merged: PR Is Ready but Open
- **Pull Request:** [#<pr-number>](<pr-url>)
- **Reason:** <gate or open question>
- **Needed from you:** <one concrete decision or action>
```

```markdown
### Merged, but Deployment Failed
- **Pull Request:** [#<pr-number>](<pr-url>), commit `<sha>`
- **Run:** <run-url>
- **Cause:** <from failed workflow log>
- **Recommendation:** <fix forward / revert / rerun>. Shall I proceed?
```
