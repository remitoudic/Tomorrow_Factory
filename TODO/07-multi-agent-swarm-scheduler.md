---
title: Add concurrency-capped multi-agent swarm scheduler and merge queue
type: feature
---

## 1. Problem

- **What is wrong.** Individual skills support parallel worktrees (`wt_up.sh <id>`), and `prepare-todo` prepares multiple backlog specs, yet there is no central scheduler deciding how many issues can run concurrently, preventing two agents from editing overlapping modules simultaneously, enforcing token/cost budgets, or serializing merges so PRs do not invalidate each other.
- **What changes.** A `swarm-scheduler` skill coordinates multiple concurrent `issue-solving` / `issue-shipping` workers across isolated worktrees with file-overlap conflict detection, configurable concurrency/cost caps, and a FIFO/priority merge queue.
- **Causes.** Per-issue worktree scripts solve filesystem and database isolation, not cross-issue planning, resource contention, or merge-rebase thrashing.

## 2. Solution proposed

- **Description.** The scheduler reads `ready` issues (gated by `create-issue-gate` and possessing specs in `docs/features/`) and runs a bounded worker pool:
  1. **Conflict-Aware Dispatch:** parses each spec's `Implementation plan` / target paths to avoid launching two issues concurrently if they touch the same files or database migration chain.
  2. **Resource & Budget Guards:** enforces `FACTORY_MAX_PARALLEL_WORKERS` (default `2`), host CPU/RAM/disk thresholds, and per-issue retry/token limits before escalating stalled workers.
  3. **Serialized Merge Queue:** merges green PRs one at a time via `ship_pr.sh`, rebasing the next queued PR onto updated `origin/<default-branch>` and re-running impacted tests before its merge.
- **Validation criteria.**
  - [ ] Given 3 `ready` issues where issues `#10` and `#11` both modify `auth/session.py`, the scheduler runs `#10` and `#12` in parallel while queuing `#11` until `#10` merges.
  - [ ] Given `FACTORY_MAX_PARALLEL_WORKERS=2`, no more than 2 worktree stacks are active simultaneously.
  - [ ] When PR `#10` merges, queued PR `#12` is automatically rebased and verified before `ship_pr.sh` merges it.

## 3. Implementation plan

1. Add scheduler config keys to `factory.config.example.env` (`FACTORY_MAX_PARALLEL_WORKERS=2`, `FACTORY_MIN_FREE_DISK_GB=10`).
2. Create `skills/04-ship/swarm-scheduler/SKILL.md` and `scripts/scheduler.py` (`--dry-run` plan preview + `--run`).
3. Implement path-overlap heuristic extracting touched directories/files from `docs/features/<id>-*.md`.
4. Implement serialized merge-queue loop invoking `ship_pr.sh` and `clean_wt.sh` after each merge.
5. Register `swarm-scheduler` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    Q["Ready Issues with Specs"] --> P{"Path Overlap or Max Workers?"}
    P -- Clear --> W["Dispatch Parallel Worktree Agents"]
    P -- Conflict or Full --> H["Hold in Queue"]
    W --> MQ["Serialized Merge Queue (ship_pr.sh)"]
    MQ --> C["clean_wt.sh + Unblock Next"]
```

## 4. Testing strategy

#### Manual testing

1. Run `scheduler.py --dry-run` on a directory containing 3 sample specs (two touching the same module) -> visible pass: prints parallel batch 1 and deferred conflicting issue -> visible fail: schedules conflicting specs simultaneously.

#### Unit tests

- `tests/test_scheduler.py`: verifies dependency/file-overlap graph scheduling, worker cap enforcement, and merge-queue ordering.

#### Integration tests

- Simulate two temporary worktrees in `/tmp` and verify the scheduler respects `FACTORY_MAX_PARALLEL_WORKERS=1` and skips dirty/unready issues.

#### End-to-end tests

- Not applicable: swarm scheduling is a CLI orchestration control plane without a browser UI.
