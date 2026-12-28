# Code Factory Gap Analysis & Roadmap (`TODO/`)

## Why `TODO/` Exists

The 15 skills across `01-intake`, `02-build`, `03-verify`, and `04-ship` cover roughly **60–65% of a production-grade Code Factory**. They already automate the inner engineering loop:

- **Intake & Spec:** stress-testing requirements (`grilling`), gating acceptance criteria (`create-issue-gate`), and writing 4-section specs (`issue-description`, `prepare-todo`).
- **Isolated Build:** provisioning per-issue git worktrees + stacks (`issue-implementation`, `wt_up.sh`) and cleaning up merged worktrees (`clean-wt`).
- **Verification:** running validation gates (`no-mistakes`), visual Playwright checks with PDF/image proof (`issue-testing`), and self-healing E2E loops (`run-e2e-local`, `run-e2e-remote`).
- **Shipping:** orchestrating end-to-end issue resolution (`issue-solving`) and gated squash-merge + deployment monitoring (`issue-shipping`).

What is still **missing** is the **hardening, portability, observability, and compounding-learning outer shell** required for an organization-grade autonomous software factory. Each file in `TODO/` specifies one missing capability in the repository's 4-section `issue-description` format so it can be converted directly into a GitHub issue and implemented by the factory itself.

---

## Code Factory Maturity Scorecard

| Level | Definition | Status in `Remus007_Code_Factory` |
|---|---|---|
| **Level 1 — Prompt Library** | Ad-hoc markdown prompts copied by hand | Surpassed |
| **Level 2 — Stage-Gated Skills** | Standardized issue/spec/PR contracts across tools | Complete (`01-intake`, `sync_skills.sh`) |
| **Level 3 — Autonomous Single-Issue Delivery** | Isolated worktrees, unit/E2E self-healing, visual QA, gated merge | **Current Baseline** (`02-build`, `03-verify`, `04-ship`) |
| **Level 4 — Hardened & Closed-Loop Production** | Security/SAST gates, adversarial review, auto-onboarding, post-deploy rollback & alerts | **Planned (Waves 1–2: `TODO-01..04`)** |
| **Level 5 — Self-Optimizing Multi-Agent Factory** | Telemetry & skill evals, scheduled tech-debt sweeps, swarm scheduler, persistent ADRs | **Planned (Wave 3: `TODO-05..08`)** |

---

## Missing Capabilities Matrix

| ID | Spec File | Priority | Pipeline Hook | Problem Solved | Target Skill |
|---|---|---|---|---|---|
| `TODO-01` | [`01-security-and-secrets-gate.md`](./01-security-and-secrets-gate.md) | `P0` | `03-verify` (pre-PR / pre-merge) | Blocks leaked secrets, vulnerable dependencies, license conflicts, and SAST issues before review | `security-gate` |
| `TODO-02` | [`02-adversarial-code-review-gate.md`](./02-adversarial-code-review-gate.md) | `P0` | `03-verify` (pre-merge) | Independent diff-review agent catches spec drift, edge cases, unsafe migrations, and weakened tests | `adversarial-review` |
| `TODO-03` | [`03-repo-onboarding-and-ci-bootstrap.md`](./03-repo-onboarding-and-ci-bootstrap.md) | `P0` | Pre-`01-intake` | Auto-detects any repo's stack, generates `factory.config.env`, and scaffolds baseline CI workflows | `repo-bootstrap` |
| `TODO-04` | [`04-post-deploy-observability-and-rollback.md`](./04-post-deploy-observability-and-rollback.md) | `P1` | Post-`04-ship` | Watches health/error budgets after merge, triggers rollback on regression, and files bug issues | `deploy-observer` |
| `TODO-05` | [`05-factory-metrics-cost-and-evals.md`](./05-factory-metrics-cost-and-evals.md) | `P1` | Cross-stage telemetry | Measures cycle time, first-pass E2E rate, token/USD cost per PR, and skill regression evals | `factory-evals` |
| `TODO-06` | [`06-dependency-and-tech-debt-maintenance.md`](./06-dependency-and-tech-debt-maintenance.md) | `P2` | Scheduled loop → `01-intake` | Automates dependency updates, dead-code sweeps, doc-drift detection, and flaky-test quarantine | `tech-debt-sweeper` |
| `TODO-07` | [`07-multi-agent-swarm-scheduler.md`](./07-multi-agent-swarm-scheduler.md) | `P2` | Orchestration across `02-build`–`04-ship` | Caps concurrent worktrees, avoids file-overlap collisions, enforces budgets, and orders merge queues | `swarm-scheduler` |
| `TODO-08` | [`08-factory-memory-and-adrs.md`](./08-factory-memory-and-adrs.md) | `P2` | Cross-run knowledge | Persists ADRs, review lessons, and post-mortem rules into context loaded by future runs | `factory-memory` |

---

## Rollout Roadmap

```mermaid
flowchart LR
    B["Baseline (15 Skills: Intake, Build, Verify, Ship)"] --> W1["Wave 1 P0: Security, Adversarial Review, Repo Onboarding"]
    W1 --> W2["Wave 2 P1: Post-Deploy Rollback, Metrics and Evals"]
    W2 --> W3["Wave 3 P2: Tech-Debt Loops, Swarm Scheduler, Factory Memory"]
```

- **Wave 1 (`P0` — Safety & Portability):** Implement `TODO-01`, `TODO-02`, and `TODO-03` so the factory can safely onboard any repository and enforce security + adversarial review before code merges.
- **Wave 2 (`P1` — Closed-Loop Production):** Implement `TODO-04` and `TODO-05` so post-deploy failures feed back automatically into `01-intake` and skill changes are measured with regression evals.
- **Wave 3 (`P2` — Scale & Compounding Intelligence):** Implement `TODO-06`, `TODO-07`, and `TODO-08` for scheduled maintenance, conflict-free parallel swarms, and institutional memory.

---

## How to Implement a `TODO/` Spec

1. Pick a spec from `TODO/` (start with `TODO/01-security-and-secrets-gate.md`).
2. Create a GitHub issue referencing the spec or run `/issue-solving` against it in an isolated worktree.
3. Place the new skill under `skills/<stage>/<skill-name>/SKILL.md` (and scripts under `scripts/`).
4. Register the new skill in [`../factory.manifest.yaml`](../factory.manifest.yaml) and update its `roadmap_gaps` entry.
5. Verify locally before opening a PR:
   ```bash
   ./scripts/verify_sanitized.sh
   ./sync_skills.sh --check
   ```
