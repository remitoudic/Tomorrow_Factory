---
title: Add an independent review skill and require it before merging
type: feature
---

## 1. Problem

### What is wrong

The factory has no independent review. The agent that writes a change also judges it, and `ship_pr.sh` only checks that nobody requested changes on GitHub. In earlier runs, independent reviewers found real defects after all tests had passed, but they were started with temporary scripts that other agents do not have.

### What changes

A new skill, `/issue-review`, has a change reviewed by other AI tools. It works in every project and with the tools that are installed on the machine. `/issue-solving` and `/issue-shipping` use it, and a pull request is not merged without a review of its current code.

### Causes

`TODO/02-adversarial-code-review-gate.md` describes such a gate, but it was never built.

## 2. Solution proposed

### Description

1. `factory review <id>` collects the issue description, the change, and a copy of the branch in a folder outside the repository. It starts the reviewers there at the same time, each with a time limit and without write access.
2. Without settings, it uses the first two tools that work from: Claude Code, Grok, Antigravity, Cursor, OpenCode. If one fails, it tries the next one. `FACTORY_REVIEWERS` selects the reviewers of a project, and `FACTORY_REVIEWER_<NAME>_CMD` adds any other tool.
3. If no tool works, the agent reviews with a fresh subagent and adds the result with `--add`.
   The author's model is given with `--author`. A tool with the same model is not started, models of other companies come first, and at least one review must come from another model.
4. The agent checks each finding, fixes the confirmed ones with a test, and starts another round. Reviewers then also see the earlier findings.
5. `--post` writes the result as a comment on the pull request. It refuses while a reviewer asks for changes, unless a reason is given, which is shown in the comment.
6. `ship_pr.sh` merges only when a comment of a person with access to the repository covers the current change. A rebase or a new test report does not make a review outdated. A change to the code does.

```mermaid
flowchart LR
    PR["Pull request open"] --> R["factory review"]
    R --> Q{"Changes needed?"}
    Q -- Yes --> F["Check and fix findings"]
    F --> R
    Q -- No --> P["Post result on the pull request"]
    P --> S["ship_pr.sh gate"]
```

### Validation criteria

- [ ] Two working reviewers run, and their reviews and verdicts are shown.
- [ ] When a reviewer fails, takes too long, or gives no verdict, it never counts as an approval, and the next installed tool is tried.
- [ ] A tool that the factory does not know works with only settings.
- [ ] When no tool works, the command says how to continue, and a review can be added with `--add`.
- [ ] `--post` refuses when no reviewer finished, when a reviewer asks for changes and no reason is given, and when the code changed after the review.
- [ ] `ship_pr.sh` blocks a pull request without a review, with an outdated review, and with a review comment of a person without access to the repository.
- [ ] After a rebase without conflicts, and after a commit that only adds the test report, the review still counts.
- [ ] The model that wrote the code never reviews it. A result can only be posted when a review by another, known model finished, and the comment shows how independent the reviews are.
- [ ] Two rounds of the same issue cannot run at once, and a posted approval can be withdrawn.
- [ ] `/issue-solving` and `/issue-shipping` contain the review step.

## 3. Implementation plan

1. Add `skills/03-verify/issue-review/` with `SKILL.md`, `scripts/review.sh`, and `scripts/run_reviewers.py`. Register the skill in the manifest and `factory review` in the CLI.
2. Add `review_covers` and `review_status` to `wt_lib.sh`. `review_covers` compares the reviewed commit with the current one, without the test report. After a rebase, it replays the reviewed change on the new base and expects the same result.
3. Use them in `ship_pr.sh` for the `REVIEW` gate and in `wt_state.sh` for the new step `phase2-review`.
4. Add the step to `/issue-solving` and `/issue-shipping`, and describe the settings in `factory.config.example.env`.
5. Update the README, the architecture page, and the roadmap. The check for weakened tests in `TODO/02` stays open.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Run `factory review 1` on a change with a clear defect, with real tools.
   - Pass: Two reviews are shown, and at least one says `changes needed` and names the defect.
   - Fail: No review is shown, or both approve.
2. Run `factory review 1 --post` with a summary.
   - Pass: The command refuses, because a reviewer asks for changes.
   - Fail: A comment is posted.
3. Fix the defect, commit, and run `factory review 1` again.
   - Pass: Both reviewers approve.
   - Fail: The old findings are shown as the result.

#### Unit tests

- `tests/test_issue_review.sh`: choice of reviewers, next tool after a failure, time limit, missing verdict, models of the author and the reviewers, custom tool, and the coverage after a rebase, a report commit, and a code change.

#### Integration tests

- `tests/test_issue_review.sh`: `--add` and `--post` with a fake `gh`.
- `tests/test_ship_pr.sh`: the `REVIEW` gate with a missing, outdated, foreign, and valid review comment.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
