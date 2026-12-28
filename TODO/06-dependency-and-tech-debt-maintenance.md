---
title: Add scheduled dependency, dead-code, and flaky-test maintenance loops
type: feature
---

## 1. Problem

- **What is wrong.** `Remus007_Code_Factory` operates reactively on user-filed issues and failing E2E runs (`run-e2e-local`, `run-e2e-remote`), but has no proactive maintenance loop to keep dependencies patched, remove dead code or stale `known_failures.txt` rules, sync drifted docs, or file targeted cleanup tickets.
- **What changes.** A `tech-debt-sweeper` skill runs on a weekly schedule (via CI cron or local scheduler), produces small, scoped maintenance PRs for low-risk updates and opens prioritized GitHub issues for larger refactors or persistent test flakes.
- **Causes.** Maintenance work is easily postponed when all factory automation is triggered only by feature issues or urgent E2E breakages.

## 2. Solution proposed

- **Description.** Running `/tech-debt-sweeper` (or its scheduled CI job) performs four bounded checks:
  1. **Dependency & Security Updates:** checks outdated packages (`npm outdated`, `pip list --outdated`) and groups safe patch/minor updates separately from breaking major upgrades.
  2. **Flaky-Test & Known-Failure Audit:** inspects `known_failures.txt` and recent E2E logs; opens a deflake issue for entries older than 14 days and PRs removing `STALE` rules already passing on default branch.
  3. **Worktree & Doc Drift Audit:** runs `clean_wt.sh --dry-run`, verifies `factory.manifest.yaml` matches `skills/`, and checks broken relative links in `docs/`.
  4. **Dead-Code Sweep:** runs configured static unused-code checks (`vulture`, `knip`, `ts-prune`) and opens scoped cleanup issues (capped at 3 new issues per run to prevent backlog spam).
- **Validation criteria.**
  - [ ] Given a `known_failures.txt` entry older than 14 days, the sweeper reports it as overdue and drafts one deduplicated GitHub issue.
  - [ ] Given a broken relative link in documentation or a missing manifest entry, the audit exits non-zero with exact file and line.
  - [ ] Major dependency upgrades are never auto-merged; they are opened as separate issues or draft PRs with changelog highlights.

## 3. Implementation plan

1. Create `skills/01-intake/tech-debt-sweeper/SKILL.md` and `scripts/sweep_debt.py`.
2. Add deduplication check (`gh issue list --search`) so repeated weekly runs update existing open maintenance issues rather than creating duplicates.
3. Add a capped issue-creation guard (`--max-issues 3`, `--dry-run` default).
4. Add an optional weekly `.github/workflows/factory-maintenance.yml` template.
5. Register `tech-debt-sweeper` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    T["Weekly Trigger"] --> C1["Dependency Patch Audit"]
    T --> C2["Known-Failures Age Check"]
    T --> C3["Manifest and Docs Drift Check"]
    C1 --> O["Small Patch PR or Deduplicated Issue"]
    C2 --> O
    C3 --> O
```

## 4. Testing strategy

#### Manual testing

1. Run `sweep_debt.py --dry-run` against the factory repo -> visible pass: prints manifest, link, and stale-rule report without modifying files or GitHub -> visible fail: mutates repo or crashes on missing optional tools.

#### Unit tests

- `tests/test_sweep_debt.py`: tests `known_failures.txt` age parsing, issue deduplication matching, and `--max-issues` cap enforcement.

#### Integration tests

- Run `sweep_debt.py --dry-run` in a temporary repo with a deliberately broken manifest path and confirm it detects and reports the mismatch.

#### End-to-end tests

- Not applicable: maintenance sweeps run as CLI/cron audits without a browser UI.
