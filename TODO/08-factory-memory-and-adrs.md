---
title: Add persistent factory memory, ADRs, and post-mortem guardrails
type: feature
---

## 1. Problem

- **What is wrong.** Every `issue-solving` or `issue-implementation` run starts from a fresh agent context. Architectural decisions made during `grilling`, recurring PR review feedback, and root causes from production regressions live only in closed PR threads or chat logs, causing agents to repeat the same mistakes across runs.
- **What changes.** A `factory-memory` skill captures concise Architectural Decision Records (ADRs) and post-mortem guardrails under `docs/adr/` and `.factory/rules.md`, and injects relevant entries automatically during `01-intake` (`issue-description`) and `02-build` (`issue-implementation`).
- **Causes.** Without a structured, git-versioned memory layer, agent learning remains ephemeral within single conversation sessions.

## 2. Solution proposed

- **Description.**
  1. **Capture (`record_adr.py` / skill step):** After `grilling` resolves major tradeoffs, or after `adversarial-review` / `deploy-observer` catches a recurring failure pattern, the factory writes a short, numbered ADR (`docs/adr/NNNN-<slug>.md`) or appends a scoped rule to `.factory/rules.md` (tagged by file glob, e.g. `services/backend/**`).
  2. **Retrieve (`query_memory.py`):** During `issue-description` and `issue-implementation`, the factory matches changed/target paths and keywords against `docs/adr/` and `.factory/rules.md` and loads only the top relevant constraints into the agent prompt.
  3. **Prune:** Stale rules referencing deleted paths are flagged during `tech-debt-sweeper` runs.
- **Validation criteria.**
  - [ ] Given a new ADR created via `record_adr.py`, it receives the next sequential 4-digit ID, follows standard Context/Decision/Consequences format, and contains zero PII or secrets.
  - [ ] Given a path-scoped rule in `.factory/rules.md` for `tests/e2e/**`, `query_memory.py --paths tests/e2e/login.spec.ts` returns that rule while omitting unrelated rules.
  - [ ] Output size from `query_memory.py` is capped (e.g. `<= 2000` tokens) to prevent context bloat.

## 3. Implementation plan

1. Define ADR template (`docs/adr/0000-template.md`) and path-scoped rule format (`.factory/rules.md`).
2. Create `skills/01-intake/factory-memory/SKILL.md` plus `scripts/record_adr.py` and `scripts/query_memory.py`.
3. Hook `query_memory.py` into `issue-description` and `issue-implementation` Phase 1/2 checklists.
4. Register `factory-memory` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    G["Grilling / Review / Post-Mortem"] --> R["record_adr.py -> docs/adr + .factory/rules.md"]
    R --> Q["query_memory.py (Path + Keyword Match)"]
    Q --> S["01-intake and 02-build Agent Context"]
```

## 4. Testing strategy

#### Manual testing

1. Create a sample ADR with `record_adr.py` and query it via `query_memory.py --paths ...` -> visible pass: numbered ADR created and retrieved cleanly -> visible fail: duplicate numbering or unbounded output.

#### Unit tests

- `tests/test_factory_memory.py`: verifies sequential ADR numbering, path-glob matching, token-budget truncation, and secret-redaction checks.

#### Integration tests

- Verify `verify_sanitized.sh` scans `docs/adr/` and `.factory/rules.md` cleanly.

#### End-to-end tests

- Not applicable: factory memory indexing and retrieval operate on local markdown files via CLI.
