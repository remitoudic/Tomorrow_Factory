---
title: Give each worktree its own ports and running services
type: bug
---

## 1. Problem

### What is wrong

The factory says several agents can work at once in isolated stacks, but every worktree gets the same addresses. Reproduced: worktrees 9 and 10 both receive `BASE_URL=http://localhost:3000`. Tests for one issue can therefore run against another issue's app.

Related gaps in `wt_up.sh`:

- It prints `READY` without checking that the app responds. `FACTORY_HEALTH_URL` is never polled.
- `BACKEND_URL` is set to the health-check address, ending in `/health`, instead of the backend's base address.
- `issue-implementation` promises "free ports derived from `<id>`" and a `--reset-db` option. Neither exists.
- It does not copy `.env`, while `e2e_worktree.sh` does.

### What changes

Two worktrees can run at the same time, each with its own addresses and data, and `READY` means the app responds.

### Causes

- `wt_up.sh` writes the shared `FACTORY_APP_URL` and `FACTORY_HEALTH_URL` into every worktree's `env` file, and it assigns no ports.
- `Inferred:` with fixed ports in a Compose file, the second stack fails to start because the port is taken. This is based on the example command, `docker compose up -d --build`, which passes no port settings.
- `Inferred:` if a Compose file sets a fixed project `name`, the example `docker compose down -v` in one worktree also deletes the other's volumes. This is based on Compose grouping resources by project name.

## 2. Solution proposed

### Description

`wt_up.sh` assigns ports and a Compose project name to the worktree, passes them to the stack command, and waits for the health address before printing `READY`.

### Validation criteria

- [ ] Two worktrees started one after the other have different `BASE_URL` and `BACKEND_URL` values.
- [ ] Both apps respond at the same time, each at its own address.
- [ ] `wt_down.sh` for one worktree leaves the other's containers and volumes in place.
- [ ] `wt_up.sh` exits non-zero when the health address does not respond within the configured time.
- [ ] `BACKEND_URL` does not contain the health-check path.
- [ ] Restarting a worktree keeps its addresses.
- [ ] Every `wt_up.sh` option named in the skill files exists.

## 3. Implementation plan

1. Assign frontend and backend ports to each worktree and save them in its state directory. Search for free ports under a lock, and skip ports saved for other worktrees.
2. Export the ports and a unique `COMPOSE_PROJECT_NAME` before running the stack-up and stack-down commands.
3. Add settings for address templates, a separate backend base address, and the health timeout to `factory.config.example.env`.
4. Poll the health address before printing `READY`.
5. Copy `.env` when it exists, as `e2e_worktree.sh` does.
6. Implement `--reset-db`: run `FACTORY_DB_RESET_CMD`, then start the stack. Fail before changing anything when the command is not set.
7. Document how a target project's Compose file must use the port variables.

```mermaid
sequenceDiagram
    participant A as Agent
    participant U as wt_up.sh
    participant S as Worktree stack
    A->>U: Start worktree
    U->>U: Assign or reuse ports
    U->>S: Start with ports and project name
    loop Until healthy or timed out
        U->>S: Check health address
    end
    U-->>A: READY with addresses, or an error
```

**Decisions:**

- **Ports:** search for free ports at first start and save them, so that restarts keep the same addresses.
- **Database reset:** add `--reset-db` with a configurable command, `FACTORY_DB_RESET_CMD`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Start worktrees for two issues and open both addresses (in a browser or with `curl`).
   - Pass: Both apps load, at different addresses.
   - Fail: One stack fails to start, or both addresses are the same.
2. Stop the first worktree with `wt_down.sh` and reload the second app.
   - Pass: The second app still works with its data.
   - Fail: The second app is down or its data is gone.
3. Set a stack command that does not start the app, then run `wt_up.sh <id>`.
   - Pass: It fails after the timeout and names the health address.
   - Fail: It prints `READY`.

#### Unit tests

- `tests/test_wt_up.sh`: two IDs produce different ports.
- `tests/test_wt_up.sh`: a repeated run reuses the saved ports.
- `tests/test_wt_up.sh`: `BACKEND_URL` has no health path.
- `tests/test_wt_up.sh`: every option named in the skill files is accepted.

#### Integration tests

- Small Compose app plus two worktrees: both respond, and stopping one keeps the other's containers and volumes.
- Stack command that starts nothing: `wt_up.sh` exits non-zero after the timeout.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
