---
title: Add post-deploy observability, canary check, and rollback loop
type: feature
---

## 1. Problem

- **What is wrong.** `issue-shipping` (`ship_pr.sh`) currently watches the GitHub Actions deployment workflow (`deploy.yml`) until completion, and `run-e2e-remote` checks a single health URL, but neither monitors real post-deploy error rates, latency regressions, or container crash loops after traffic hits production—nor do they automate rollback or file regression issues back into `01-intake`.
- **What changes.** A `deploy-observer` skill under `skills/04-ship/` monitors the live deployment window after merge, evaluates health endpoints and configured error/log telemetry over a soak period, recommends or triggers rollback on threshold breach, and opens a structured regression issue ready for `issue-solving`.
- **Causes.** The current factory ends at deployment completion rather than closing the loop from production telemetry back into backlog intake.

## 2. Solution proposed

- **Description.** Immediately after `ship_pr.sh` reports `DEPLOY OK`, `deploy_observe.sh <sha>` runs a configurable soak window (default 10 minutes):
  1. Polls `$FACTORY_PROD_HEALTH_URL` for HTTP status, latency budget, and version/SHA match.
  2. Queries an optional telemetry hook (`$FACTORY_TELEMETRY_CMD`, e.g., Sentry release issues, Prometheus/Grafana error rate, or structured container error logs).
  3. If health fails or error budget is exceeded:
     - Halts further merges by labeling/pausing the factory queue.
     - Executes `$FACTORY_ROLLBACK_CMD` only when `FACTORY_AUTO_ROLLBACK=1` (otherwise stops and asks for human confirmation with exact rollback command).
     - Creates a sanitized GitHub bug issue (`Regression after <sha>`) containing timeline, failing health/error metrics, and `Reference: PR #<pr>` so `01-intake` can pick it up immediately.
- **Validation criteria.**
  - [ ] Given a healthy deployment across the full soak window, `deploy_observe.sh` exits `0` and logs `OBSERVE OK`.
  - [ ] Given consecutive HTTP 5xx responses on `$FACTORY_PROD_HEALTH_URL`, `deploy_observe.sh` exits non-zero, opens a sanitized regression issue (unless `--no-issue`), and never leaks secrets or raw stack traces containing PII.
  - [ ] When `FACTORY_AUTO_ROLLBACK=0` (safe default), no destructive rollback or revert runs automatically; the exact rollback action is presented to the operator.

## 3. Implementation plan

1. Add optional config keys to `factory.config.example.env` (`FACTORY_SOAK_SECONDS=600`, `FACTORY_TELEMETRY_CMD`, `FACTORY_ROLLBACK_CMD`, `FACTORY_AUTO_ROLLBACK=0`).
2. Create `skills/04-ship/deploy-observer/SKILL.md` and `skills/04-ship/deploy-observer/scripts/deploy_observe.sh`.
3. Add a sanitized regression-issue generator that extracts commit SHA, PR link, and health/error deltas without raw logs or user PII.
4. Integrate `deploy_observe.sh` as an optional Step 4b in `issue-shipping`.
5. Register `deploy-observer` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    M["Merged and Deployed SHA"] --> S["Soak Window: Health + Telemetry Poll"]
    S --> H{"Within Error Budget?"}
    H -- Yes --> OK["Log OBSERVE OK"]
    H -- No --> RB{"Auto-Rollback Enabled?"}
    RB -- Yes --> R["Run Rollback Command"]
    RB -- No --> ASK["Alert Operator with Rollback Command"]
    R --> I["Open Regression Issue in 01-intake"]
    ASK --> I
```

## 4. Testing strategy

#### Manual testing

1. Run `deploy_observe.sh` against a local mock HTTP server returning `200 OK` -> visible pass: completes soak and exits `0` (`OBSERVE OK`) -> visible fail: premature exit or false alert.
2. Switch mock HTTP server to return `503` mid-soak with `FACTORY_AUTO_ROLLBACK=0` -> visible pass: exits non-zero, prints recommended rollback without mutating state -> visible fail: ignores 503 or executes unapproved rollback.

#### Unit tests

- `tests/test_deploy_observe.py`: tests threshold calculation, consecutive failure counters, and PII scrubbing in generated regression issue bodies.

#### Integration tests

- Run `deploy_observe.sh` against a local test HTTP endpoint + mock `FACTORY_TELEMETRY_CMD` script and verify exit codes and dry-run issue payload.

#### End-to-end tests

- Not applicable: post-deploy observation monitors HTTP endpoints and telemetry APIs via CLI rather than browser flows.
