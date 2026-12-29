---
title: Add independent adversarial code review gate before merge
type: feature
---

> **Partly built.** The [`issue-review`](../skills/03-verify/issue-review/SKILL.md) skill reviews each change with independent AI tools, and `ship_pr.sh` requires its result. Still open from this plan: `check_test_rigor.py`, the automatic check for skipped, deleted, or empty tests.

## 1. Problem

- **What is wrong.** Today, the same agent session (or `no-mistakes` CLI if installed) writes the implementation, runs tests, and opens the PR. Without an independent adversarial review pass, subtle issues—spec drift, missing edge cases, backward-incompatible API changes, unsafe database migrations, or weakened test assertions—can slip through green tests.
- **What changes.** An `adversarial-review` skill under `skills/03-verify/` dispatches an isolated reviewer context (with no implementation history) to audit the PR diff against the `docs/features/<id>-<slug>.md` specification and emit structured `BLOCKER` / `WARNING` / `PASS` verdicts before `issue-shipping` can merge.
- **Causes.** Single-agent implement-and-verify loops suffer from confirmation bias when judging their own code and test coverage.

## 2. Solution proposed

- **Description.** After `wt_test.sh` and `wt_e2e.sh` pass, `issue-solving` (and `ship_pr.sh`) invokes `adversarial_review.sh <id> --pr <pr-number>`. The reviewer receives only:
  - The feature spec (`docs/features/<id>-<slug>.md`)
  - `git diff origin/<default-branch>...HEAD`
  - Test and E2E results summary
  It checks five mandatory axes: (1) Spec compliance & missing acceptance criteria, (2) Destructive migrations / backward compatibility, (3) Error handling & auth boundaries, (4) Test rigor (detecting `test.skip`, mocked-away assertions, or tautological tests), and (5) Code duplication / complexity. Any `BLOCKER` finding forces a fix round before merge is permitted.
- **Validation criteria.**
  - [ ] Given a PR diff that introduces `test.skip` or drops an acceptance criterion from the spec, the review outputs `VERDICT: BLOCKED` with file, line, and rationale.
  - [ ] Given a PR diff with a destructive column drop without migration notes, the review flags a `BLOCKER` for human confirmation.
  - [ ] Given a clean diff satisfying all acceptance criteria and test rules, the review outputs `VERDICT: APPROVED` and posts a concise summary review on the PR.
  - [ ] `ship_pr.sh` rejects merging when the latest commit SHA has no `APPROVED` adversarial review record.

## 3. Implementation plan

1. Create `skills/03-verify/adversarial-review/SKILL.md` defining the strict read-only reviewer persona, rubric, and JSON/Markdown verdict schema.
2. Create `skills/03-verify/adversarial-review/scripts/prepare_review_bundle.sh` to assemble a deterministic, size-bounded diff + spec bundle into `$WT_LOG_DIR/review-bundle.md`.
3. Add a deterministic pre-check script (`check_test_rigor.py`) that flags `test.skip`, `.only`, empty assertions, or deleted test files automatically before invoking the LLM reviewer.
4. Wire the review verdict stamp (`$WT_LOG_DIR/review-verdict.json` keyed by `HEAD` SHA) into `ship_pr.sh` as a merge gate.
5. Update `skills/04-ship/issue-solving/SKILL.md` and `factory.manifest.yaml`.

```mermaid
flowchart LR
    D["PR Diff + Feature Spec"] --> R1["Deterministic Test-Rigor Check"]
    R1 --> R2["Isolated Adversarial Reviewer"]
    R2 --> V{"Any BLOCKER Findings?"}
    V -- Yes --> F["Return to 02-build Fix Loop"]
    V -- No --> A["Stamp HEAD SHA Approved for 04-ship"]
```

## 4. Testing strategy

#### Manual testing

1. Run `prepare_review_bundle.sh <id>` on a sample feature worktree -> visible pass: outputs a bounded bundle containing spec, diff, and test summary -> visible fail: missing spec or empty bundle.
2. Introduce a `test.skip(` call in a sample diff and run `check_test_rigor.py` -> visible pass: exits non-zero and names the skipped test -> visible fail: exits `0`.

#### Unit tests

- `tests/test_check_test_rigor.py`: verifies detection of `.skip`, `.only`, deleted assertion blocks, and commented-out tests across TypeScript/JS/Python diffs.

#### Integration tests

- Verify `ship_pr.sh --dry-run` fails when `$WT_LOG_DIR/review-verdict.json` targets an older commit SHA than the PR head.

#### End-to-end tests

- Not applicable: adversarial code review operates on git diffs and PR metadata without a browser UI.
