# Roadmap: What We Plan to Build Next

**The factory can already take a request from plan to release. This page lists the eight parts that are still missing, why each one matters, and the order we plan to build them in.**

Only a part of item 2 is built. New to the project? Start with the [main page](../README.md), which explains how the factory works.

---

## Where We Are Today

The factory's four steps already work: **Plan → Build → Check → Release**. We estimate that this is 60–65% of a complete factory.

What is missing is mostly what surrounds those steps: stronger safety checks, monitoring after a release, and learning from past work.

| Level | What it means | Status |
|---|---|---|
| **1. Loose instructions** | People copy and paste instructions to an AI by hand | ✅ Done |
| **2. Standard steps** | Every task follows the same steps and leaves a record | ✅ Done |
| **3. One task from start to finish** | The AI can plan, build, check, and release a single task | ✅ **We are here** |
| **4. Safe for everyday use** | Extra safety checks before release, and monitoring after it | 🔜 Planned (items 1–4) |
| **5. Improves itself** | It measures its own work, learns from it, and runs many tasks at once | 🔜 Planned (items 5–8) |

---

## The Plan in Three Phases

```mermaid
flowchart LR
    T["<b>Today</b><br/>Plan, build,<br/>check, release"]
    P1["<b>Phase 1</b><br/>Safer and<br/>easier to set up"]
    P2["<b>Phase 2</b><br/>Watch releases,<br/>measure results"]
    P3["<b>Phase 3</b><br/>Do more work,<br/>learn from it"]

    T --> P1 --> P2 --> P3

    classDef today fill:#d1fae5,stroke:#047857,color:#222
    classDef planned fill:#dbeafe,stroke:#2563eb,color:#222,stroke-dasharray: 5 4
    class T today
    class P1,P2,P3 planned
```

*Green works today. Blue with a dashed border is planned.*

### Phase 1: Make it safe and easy to set up

| Planned part | The problem today | What it will do |
|---|---|---|
| **1. [Security check](./01-security-and-secrets-gate.md)** | Changes are not automatically checked for security problems. | Stop a change that exposes a password or contains a serious security weakness |
| **2. [Independent review](./02-adversarial-code-review-gate.md)** | ✅ Other AI tools now review each change. Nothing checks automatically that tests were not weakened. | Stop a change that skips, deletes, or empties tests |
| **3. [Easier project setup](./03-repo-onboarding-and-ci-bootstrap.md)** | A developer has to prepare each new project by hand. | Look at the project and prepare most of the setup automatically |

### Phase 2: Watch releases and measure results

| Planned part | The problem today | What it will do |
|---|---|---|
| **4. [Monitoring after release](./04-post-deploy-observability-and-rollback.md)** | The factory stops watching soon after a release finishes. | Keep watching for problems, report them, and help undo a bad release |
| **5. [Cost and performance tracking](./05-factory-metrics-cost-and-evals.md)** | We can't see how fast, costly, or reliable the factory is. | Measure time, cost, and success rate, and test changes to the factory itself |

### Phase 3: Handle more work and learn from it

| Planned part | The problem today | What it will do |
|---|---|---|
| **6. [Routine maintenance](./06-dependency-and-tech-debt-maintenance.md)** | Upkeep is easy to postpone because the factory only reacts to requests. | Check regularly for outdated parts, unused code, and unreliable tests |
| **7. [Work scheduling](./07-multi-agent-swarm-scheduler.md)** | Nothing coordinates several AI assistants working at the same time. | Decide what can run together, limit spending, and release changes one at a time |
| **8. [Long-term memory](./08-factory-memory-and-adrs.md)** | Each task starts fresh, so the AI can repeat old mistakes. | Save important decisions and lessons, and use them in later tasks |

---

# For Developers

Each file in this folder is a full specification in the four-section `issue-description` format (problem, solution, implementation plan, testing strategy). You can turn one into a GitHub issue and have the factory build it.

## Technical Summary

| ID | Priority | Where it fits in the pipeline | Planned skill |
|---|---|---|---|
| [`TODO-01`](./01-security-and-secrets-gate.md) | `P0` | `03-verify` (pre-PR and pre-merge) | `security-gate` |
| [`TODO-02`](./02-adversarial-code-review-gate.md) | `P0` | `03-verify` (pre-merge) | `issue-review` (built, test check open) |
| [`TODO-03`](./03-repo-onboarding-and-ci-bootstrap.md) | `P0` | Before `01-intake` | `repo-bootstrap` |
| [`TODO-04`](./04-post-deploy-observability-and-rollback.md) | `P1` | After `04-ship` | `deploy-observer` |
| [`TODO-05`](./05-factory-metrics-cost-and-evals.md) | `P1` | Telemetry across all stages | `factory-evals` |
| [`TODO-06`](./06-dependency-and-tech-debt-maintenance.md) | `P2` | Scheduled loop into `01-intake` | `tech-debt-sweeper` |
| [`TODO-07`](./07-multi-agent-swarm-scheduler.md) | `P2` | Orchestration across `02-build` to `04-ship` | `swarm-scheduler` |
| [`TODO-08`](./08-factory-memory-and-adrs.md) | `P2` | Knowledge shared across runs | `factory-memory` |

`P0` is Phase 1, `P1` is Phase 2, and `P2` is Phase 3.

## How to Build One of These Parts

1. Pick a specification. Start with [`01-security-and-secrets-gate.md`](./01-security-and-secrets-gate.md).
2. Create a GitHub issue that references it, then run `/issue-solving <issue-number>`.
3. Put the new skill in `skills/<stage>/<skill-name>/SKILL.md`, with any scripts in that skill's `scripts/` folder.
4. Register the skill in [`factory.manifest.yaml`](../factory.manifest.yaml) and update its `roadmap_gaps` entry.
5. Check your work before opening a pull request:
   ```bash
   ./scripts/verify_sanitized.sh
   ./sync_skills.sh --check
   ```
