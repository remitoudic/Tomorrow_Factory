# Chat Status Templates for `/issue-solving`

Post these updates at each phase transition.

## Launch Roadmap

```markdown
### Issue Solving: #<id> - <Title>
- **Worktree:** `<worktree-path>` on branch `feat/<id>-<short-title>`
- **Resume state:** <NEXT from wt_state.sh, or "fresh start">
- [ ] **Phase 1: Issue Description**
- [ ] **Phase 2: Implementation & Pull Request**
- [ ] **Phase 3: Live Verification & Testing**
```

## Phase 1 Complete

```markdown
### Phase 1 Complete: Issue Description
- **Specification:** `docs/features/<id>-<slug>.md`
- **Problem Summary:** <1-2 sentences on what was broken or missing>
- **Proposed Solution:** <1-2 sentences on expected behavior>
- **Validation Criteria:** <N> validation criteria defined
- **Open Choices:** None detected (proceeding to Phase 2)
```

## Phase 2 Complete

```markdown
### Phase 2 Complete: Implementation & Pull Request
- **Branch:** `feat/<id>-<short-title>` | **Worktree:** `<worktree-path>`
- **Key Changes:** <1-3 bullets of files/logic modified>
- **Automated Tests:** All passed (<unit/lint summary>)
- **E2E Tests:** `tests/e2e/issue_<id>_<slug>.spec.ts` <N>/<N> passed (`check_failures.py`: 0 NEW)
- **Preflight:** `wt_preflight.sh` OK
- **Pull Request:** [#<pr-number>](<pr-url>)
- **Mergeability:** `MERGEABLE`
- **Independent Review:** <N> reviewers, <N> rounds, <N> findings fixed, <open remarks or "nothing open">
- **Next Step:** Starting Phase 3
```

## Phase 3 Complete

```markdown
### Phase 3 Complete: Testing & Reporting
- **Live Checks:** <N>/<N> checks passed with screenshots
- **Report:** `docs/testing/issue_<id>_manual_checks/` — [issue-<id>.pdf](<branch blob link>), commit `<sha>`
- **GitHub Issue:** [comment](<comment-url>) with attached screenshots
- **Workflow Status:** Finished successfully

> **Reminder:** after PR [#<pr-number>](<pr-url>) is merged, clean up:
> `factory wt-down <id> --purge`
> `git worktree remove <worktree-path>`
> `git branch -D feat/<id>-<short-title>`
> Or run: `factory clean-wt --apply`
```

## Pause & Failure Alerts

```markdown
### Paused at Phase 1: Open Choices Detected
Specification at `docs/features/<id>-<slug>.md` needs a decision before implementation:
- <Open Choice 1>
- <Open Choice 2>
```

```markdown
### Paused at Phase 2: Automated Tests Failed
- **Command:** `<test command>`
- **Failing test(s):** `<names>` (NEW per `check_failures.py`)
- **Action:** Fixing before committing or opening the PR.
```

```markdown
### Phase 3 Failed: Verification Step Failed
- **Failed step:** `<step number and title>`
- **Reason:** Screenshot evidence did not meet `expect`.
- **Action:** Issue comment NOT posted; report with failed verdicts committed to branch and worktree stack stopped (`wt_down.sh`).
```
