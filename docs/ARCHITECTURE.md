# Code Factory Architecture

This document defines the stage contracts, worktree isolation model, adapter configuration layer, multi-agent distribution mechanism, and extension hooks for `Tomorrow_Factory`.

---

## 1. Stage-by-Stage Artifact Contracts

Every stage consumes a well-defined input artifact from the previous stage and emits a deterministic output artifact for the next stage:

| Stage | Input Artifact | Core Responsibility | Output Artifact |
|---|---|---|---|
| **01-intake** | Raw idea, bug log, or GitHub Project `TODO` ticket | Stress-test requirements (`grilling`), enforce acceptance criteria (`create-issue-gate`), and write a structured 4-section specification | Acceptance-ready GitHub issue + `docs/features/<id>-<slug>.md` on a feature branch |
| **02-build** | Feature spec (`docs/features/<id>-<slug>.md`) | Provision an isolated git worktree + dedicated runtime stack, implement code + unit/integration tests, and clean up merged worktrees (`clean-wt`) | Tested feature branch + Pull Request (plus clean teardown post-merge) |
| **03-verify** | Feature branch / Pull Request + running worktree stack | Run static checks & lint (`no-mistakes`), have the change reviewed by independent AI tools (`issue-review`), capture Playwright visual verification (`issue-testing`), and execute self-healing E2E suites (`run-e2e-local`, `run-e2e-remote`) | Green CI checks, review result on the PR, E2E test report, and visual proof attached to issue/PR |
| **04-ship** | Verified PR + visual/test evidence | Orchestrate Phases 01–03 end-to-end (`issue-solving`), enforce merge gates, squash-merge, and monitor deployment (`issue-shipping`) | Merged PR, live deployment verification, and worktree cleanup |

---

## 2. Worktree Isolation & Adapter Config (`factory.config.env`)

To prevent concurrent agents from corrupting each other's branches, databases, or ports:

1. **One Task, One Worktree** — Each issue runs in `${FACTORY_WORKTREE_ROOT}/${FACTORY_WORKTREE_PREFIX}-<issue-id>` branched from `${FACTORY_DEFAULT_BRANCH}`.
2. **Ephemeral Runtime Stack** — Stack lifecycle commands (`FACTORY_STACK_UP_CMD`, `FACTORY_STACK_DOWN_CMD`) and health endpoints (`FACTORY_HEALTH_URL`, `FACTORY_APP_URL`) are parameterized so the same factory skills work across Docker Compose, FastAPI/SvelteKit, Node/Next.js, or other stacks.
   `wt_up.sh` reserves free ports for each worktree, saves them for later restarts, and passes `APP_PORT`, `BACKEND_PORT`, and a unique `COMPOSE_PROJECT_NAME` to the stack commands. The target project's Compose file must use the port variables (for example `${APP_PORT:-3000}:3000`) and must not set `container_name` or a fixed `name` for a volume or network. While a stack command runs, `compose_guard/` checks each Compose call and refuses it when it would use such a name, also behind a wrapper such as `make up`. Stack commands that call Docker with its full path are refused. The check does not see full paths inside a wrapper, or a login shell (`bash -l`), so do not use these.
3. **Zero Hardcoded Secrets or Client Coupling** — Skills never store repository slugs, SSH hosts, production domains, or credentials. They source `factory.config.env` at runtime, while [`factory.config.example.env`](../factory.config.example.env) documents the contract.

---

## 3. Multi-Agent Distribution (`sync_skills.sh`)

Coding agents expect skills in different root directories (`~/.gemini/config/skills`, `~/.gemini/skills`, `~/.claude/skills`, `~/.cursor/skills`, `~/.config/opencode/skills`).

`sync_skills.sh` maintains a single canonical tree under `skills/<stage>/<skill-name>/` and:
- Projects per-skill symlinks into all five agent roots without duplicating files.
- Resolves compatibility aliases from [`.sync-aliases`](../.sync-aliases) (`grill-me`, `prepare_todo`, `issue-implementing`, `clean_wt`).
- Respects per-agent exclusions in [`.sync-ignore`](../.sync-ignore).
- Generates thin OpenCode `/` command wrappers under `~/.config/opencode/commands/` from each skill's YAML frontmatter `description`.
- Changes only links that point into `skills/` and commands that it generated. Your own links and commands with the same name stay and are reported as `CONFLICT`; `--replace-links` switches such links to the factory.
- Preserves agent-internal state (`synced/`, `.trash/`, `.antigravity-install-manifest.json`).

---

## 4. Planned Extension Hooks (`TODO/`)

The outer closed-loop factory shell will attach to the four core stages at these extension points:

```mermaid
flowchart LR
    S1["01-intake"] --> S2["02-build"]
    S2 --> G1["TODO-01: Security Gate"]
    G1 --> S3["03-verify"]
    S3 --> S4["04-ship"]
    S4 --> O1["TODO-04: Post-Deploy Observability & Rollback"]
    O1 --> M1["TODO-05 & 08: Metrics, Evals & Factory Memory"]
    M1 --> S1
```

| Hook Point | Planned Spec | Role in Pipeline |
|---|---|---|
| Pre-repository setup | `TODO/03-repo-onboarding-and-ci-bootstrap.md` | Auto-generates `factory.config.env` and baseline CI workflows for new repos |
| Between Build & Verify | `TODO/01-security-and-secrets-gate.md` | SAST, dependency/license audit, and secret scanning gate |
| Between Build & Verify | `TODO/02-adversarial-code-review-gate.md` | Partly built as `issue-review`, which `ship_pr.sh` requires before a merge. Still planned: a check for weakened tests |
| Across concurrent runs | `TODO/07-multi-agent-swarm-scheduler.md` | Concurrency caps, conflict detection, and merge-queue scheduling |
| Post-Ship | `TODO/04-post-deploy-observability-and-rollback.md` | Monitors error rates/health post-deploy and triggers rollback or bug issues |
| Continuous Improvement | `TODO/05-factory-metrics-cost-and-evals.md` | Tracks cycle time, token cost per PR, and skill regression evals |
| Scheduled Maintenance | `TODO/06-dependency-and-tech-debt-maintenance.md` | Automated dependency bumps, dead-code sweeps, and flaky-test quarantine |
| Cross-Run Knowledge | `TODO/08-factory-memory-and-adrs.md` | Persists ADRs and post-mortem guardrails for future agent runs |
