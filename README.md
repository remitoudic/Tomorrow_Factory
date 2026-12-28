# Remus007_Code_Factory

A modular, config-driven **Agentic Code Factory** — structured coding-agent skills, isolated git worktree workflows, self-healing QA gates, and an explicit architectural roadmap for autonomous software delivery.

---

## What Is a Code Factory?

A **Code Factory** (also called an *agentic software factory*) is a repeatable, stage-gated **assembly line for shipping software** in which AI coding agents execute well-defined engineering stages instead of ad-hoc chat prompts.

Four properties turn a collection of prompts into a true factory:

1. **Contract-Driven Stages** — Each stage produces a structured artifact consumed by the next stage (an acceptance-gated issue → a 4-section feature spec → an isolated git worktree and PR → automated & visual verification → merge and release).
2. **Isolation & Concurrency** — Every task executes in its own dedicated git worktree and isolated runtime stack so multiple agents can build, test, and verify features in parallel without stepping on each other.
3. **Deterministic Quality Gates** — Static analysis, unit/integration tests, Playwright E2E self-healing loops, visual UI checks, and sanitization scanners block defects before a human ever needs to review.
4. **Closed-Loop Evolution** — Production telemetry, review findings, and factory metrics feed back into new issues, sharper skills, and automated maintenance.

```mermaid
flowchart LR
    H["Human / Backlog"] --> S1["01-intake (Triage & Spec)"]
    S1 --> S2["02-build (Isolated Worktree)"]
    S2 --> S3["03-verify (Tests, E2E & Visual QA)"]
    S3 --> S4["04-ship (PR, Merge & Deploy)"]
    S4 -. "Planned in TODO/" .-> S5["Observe, Measure & Learn"]
    S5 -. "Feedback Loop" .-> H
```

---

## Pipeline Stages & Skill Inventory (15 Skills)

All skills live under `skills/<stage>/<skill-name>/` and are decoupled from any specific project via [`factory.config.example.env`](./factory.config.example.env).

| Stage | Purpose | Skills |
|---|---|---|
| **01-intake** | Stress-test ideas, enforce acceptance criteria, triage issues, and write feature specs | `grilling`, `create-issue-gate`, `issues`, `github-issue-creator`, `issue-description`, `prepare-todo`, `team-collaboration-issue` |
| **02-build** | Implement specs in isolated git worktrees and clean up merged environments | `issue-implementation`, `clean-wt` |
| **03-verify** | Run validation gates, capture visual Playwright proof, and run local/remote E2E self-healing loops | `no-mistakes`, `issue-testing`, `run-e2e-local`, `run-e2e-remote` |
| **04-ship** | Orchestrate end-to-end delivery from issue to PR, merge gating, and deployment tracking | `issue-solving`, `issue-shipping` |

*Compatibility aliases configured in [`.sync-aliases`](./.sync-aliases): `grill-me` → `grilling`, `prepare_todo` → `prepare-todo`, `issue-implementing` → `issue-implementation`, `clean_wt` → `clean-wt`.*

---

## What Is Missing (`TODO/`)

The current 15 skills cover roughly **60–65% of a full Code Factory** — strong on intake, isolated worktree builds, E2E/visual verification, and shipping. What is still missing is the **hardening and closed-loop outer shell** documented in [`TODO/README.md`](./TODO/README.md):

1. **Security & Secrets Gate** (`TODO/01-security-and-secrets-gate.md`) — SAST, dependency/license scanning, and pre-push secret checks.
2. **Adversarial Code Review Gate** (`TODO/02-adversarial-code-review-gate.md`) — Independent diff review agent checking architecture, edge cases, and test quality before merge.
3. **Repo Onboarding & CI Bootstrap** (`TODO/03-repo-onboarding-and-ci-bootstrap.md`) — Automated discovery and setup of `factory.config.env` and CI workflows for new repositories.
4. **Post-Deploy Observability & Rollback** (`TODO/04-post-deploy-observability-and-rollback.md`) — Post-merge canary/error-rate monitoring, automated rollback triggers, and incident issue creation.
5. **Factory Metrics, Cost & Evals** (`TODO/05-factory-metrics-cost-and-evals.md`) — Cycle time, first-pass E2E rate, token cost per merged PR, and skill regression evals.
6. **Dependency & Tech-Debt Maintenance** (`TODO/06-dependency-and-tech-debt-maintenance.md`) — Scheduled dependency upgrades, dead-code sweeps, and flaky-test quarantine loops.
7. **Multi-Agent Swarm Scheduler** (`TODO/07-multi-agent-swarm-scheduler.md`) — Concurrency limits, merge-queue coordination, and conflict-aware worktree scheduling.
8. **Factory Memory & ADRs** (`TODO/08-factory-memory-and-adrs.md`) — Persistent architectural decision records and post-mortem rules fed back into future runs.

---

## Repository Structure

```text
Remus007_Code_Factory/
├── README.md                        # Code Factory overview, pipeline diagram, quick start
├── LICENSE                          # MIT License
├── factory.config.example.env       # Target project adapter configuration template
├── factory.manifest.yaml            # Machine-readable stage, skill, and roadmap registry
├── sync_skills.sh                   # Stage-aware multi-agent symlink & command installer
├── .sync-aliases                    # Legacy/alternate skill name aliases
├── .sync-ignore                     # Per-agent skill exclusion rules
├── docs/
│   └── ARCHITECTURE.md              # Stage contracts, worktree model, and extension hooks
├── scripts/
│   └── verify_sanitized.sh          # Automated secret, PII, and leak-guard scanner
├── skills/
│   ├── README.md                    # Stage conventions and skill authoring guide
│   ├── 01-intake/
│   ├── 02-build/
│   ├── 03-verify/
│   └── 04-ship/
└── TODO/                            # Gap analysis and specs for missing factory modules
```

---

## Quick Start

1. **Configure a target repository** by copying the adapter template into your project root:
   ```bash
   cp factory.config.example.env /path/to/your-project/factory.config.env
   ```
2. **Preview skill installation** across your local coding agents without modifying anything:
   ```bash
   ./sync_skills.sh --dry-run
   ```
3. **Install skills** (creates symlinks and OpenCode `/` command wrappers):
   ```bash
   ./sync_skills.sh
   ```
4. **Verify symlink health or scan for leaks**:
   ```bash
   ./sync_skills.sh --check
   ./scripts/verify_sanitized.sh
   ```

---

## Supported Coding Agents

`sync_skills.sh` distributes skills from a single source of truth into:

- **Antigravity** (`~/.gemini/config/skills` & `~/.gemini/antigravity/skills`)
- **Gemini CLI** (`~/.gemini/skills`)
- **Claude Code** (`~/.claude/skills`)
- **Cursor** (`~/.cursor/skills`)
- **OpenCode** (`~/.config/opencode/skills` + `~/.config/opencode/commands`)

---

## License

Released under the [MIT License](./LICENSE).
