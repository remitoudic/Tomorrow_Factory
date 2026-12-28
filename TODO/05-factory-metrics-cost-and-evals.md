---
title: Add factory metrics, cost tracking, and skill regression evals
type: feature
---

## 1. Problem

- **What is wrong.** While the factory executes end-to-end issue pipelines, there is no structured telemetry measuring lead time, first-pass PR approval rate, E2E flake rate, token/USD cost per merged issue, or whether edits to a `SKILL.md` actually improve or degrade agent accuracy.
- **What changes.** A `factory-evals` skill and lightweight JSONL telemetry collector record per-run stage timings, retry counts, gate outcomes, and token budgets, paired with an automated eval harness that benchmarks skills against golden fixture tasks before merging factory changes.
- **Causes.** Skills and orchestration scripts evolved iteratively without a quantitative feedback loop or regression suite for agent instructions.

## 2. Solution proposed

- **Description.**
  1. **Run Telemetry (`factory_metrics.py`):** Stages emit compact JSONL events (`stage`, `issue_id`, `duration_sec`, `retries`, `outcome`, `tokens_used`) to `${FACTORY_STATE_ROOT}/metrics.jsonl`. A report command summarizes 7-day and 30-day cycle time, first-pass green rate, top failing gates, and mean cost per shipped PR.
  2. **Skill Eval Harness (`eval_skills.py`):** Defines deterministic fixture scenarios (e.g., malformed Mermaid detection, `wt_preflight.sh` hygiene rules, `issue-description` 4-section completeness, `check_failures.py` triage) plus optional LLM grading checks when `SKILL.md` files are modified.
- **Validation criteria.**
  - [ ] Given sample `metrics.jsonl` records, `factory_metrics.py report` computes exact median cycle time, first-pass green percentage, and gate failure breakdown.
  - [ ] Given a modification to `wt_preflight.sh` or `check_failures.py`, `eval_skills.py` runs all fixture assertions and exits non-zero on regression.
  - [ ] Metrics files never store secrets, prompt transcripts with PII, or user credentials.

## 3. Implementation plan

1. Create `skills/03-verify/factory-evals/SKILL.md`, `scripts/factory_metrics.py`, and `scripts/eval_skills.py`.
2. Add golden fixture cases under `skills/03-verify/factory-evals/fixtures/`.
3. Add optional telemetry hooks in `wt_up.sh`, `wt_e2e.sh`, `wt_preflight.sh`, and `ship_pr.sh` (no-op if disabled).
4. Wire `eval_skills.py --offline` into `.github/workflows/sanitization-check.yml`.
5. Register `factory-evals` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    R["Stage Runs (01-04)"] --> M["metrics.jsonl Telemetry"]
    M --> D["Cycle Time, Cost and Flake Dashboard"]
    F["Golden Fixtures"] --> E["eval_skills.py Harness"]
    E --> G["Pass/Fail Skill Regression Gate"]
```

## 4. Testing strategy

#### Manual testing

1. Feed synthetic `metrics.jsonl` entries to `factory_metrics.py report` -> visible pass: prints markdown summary table with accurate totals -> visible fail: crash or incorrect percentages.
2. Run `eval_skills.py --offline` -> visible pass: executes all fixture checks and prints `EVALS OK` -> visible fail: missed regression or non-zero exit on clean repo.

#### Unit tests

- `tests/test_factory_metrics.py`: validates JSONL parsing, aggregation math, and empty/corrupt line handling.
- `tests/test_eval_skills.py`: verifies fixture runner pass/fail exit codes.

#### Integration tests

- Run `eval_skills.py --offline` inside CI against `sync_skills.sh`, `verify_sanitized.sh`, `check_failures.py`, and `clean_wt.sh`.

#### End-to-end tests

- Not applicable: metrics aggregation and offline skill evals run via CLI without a browser UI.
