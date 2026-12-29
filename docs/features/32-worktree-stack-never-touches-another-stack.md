---
title: Stop worktree stacks from touching other running apps
type: bug
---

## 1. Problem

### What is wrong

With settings that differ from the example, one worktree can still affect another stack. This was found in the review of PR #23. Cases 1 to 4 were reproduced without Docker. Case 5 comes from reading the code.

1. With a fixed `FACTORY_APP_URL` or `FACTORY_HEALTH_URL`, `wt_up.sh` only warns and prints `READY` when any other app answers there. A fixed `FACTORY_BACKEND_URL` gives no warning.
2. When `FACTORY_STACK_RESTART_CMD` is empty, `--restart` runs the stop command. In the example, that is `docker compose down -v`, which deletes the data.
3. The `env` file lacks `COMPOSE_PROJECT_NAME` but exports `APP_PORT` and `BACKEND_PORT`. A manual `docker compose` command can reach the main checkout's stack, and restarting the main stack from that shell uses the worktree's ports.
4. `BACKEND_URL` keeps the health path when the health address has no `http://`.
5. Volumes with a fixed `name:` are shared between worktrees, so `down -v` in one can delete the main checkout's data.

### What changes

A worktree reports `READY` only for its own app, a restart never deletes data, and manual commands reach only the stack of that worktree.

### Causes

- Fixed addresses are accepted with a warning.
- The restart fallback reuses the stop command.
- The `env` file does not contain the Compose project name.
- The Compose file is not checked for fixed volume names.

## 2. Solution proposed

### Description

`wt_up.sh` stops when it would start a stack with a fixed address, or when a Compose call uses fixed container, volume or network names. `wt_down.sh` does not run the stop command in that case. `--restart` without a restart command only runs the start command. The `env` file contains the Compose project name. The skills restart the main stack in a clean environment.

### Validation criteria

- [ ] Starting a stack with a fixed app, backend or health address exits with a non-zero code and names the setting.
- [ ] `--restart` with an empty `FACTORY_STACK_RESTART_CMD` never runs the stop command.
- [ ] After sourcing the `env` file, a manual `docker compose` command uses the worktree's own project.
- [ ] The command that the skills give for restarting the main stack uses the main ports and the main project.
- [ ] `BACKEND_URL` never contains the health path.
- [ ] A Compose file with a fixed volume name stops `wt_up.sh` before anything is started.
- [ ] `--reset-db` in one worktree keeps the data of another running worktree.

## 3. Implementation plan

1. In `wt_up.sh`, stop on fixed addresses when a stack is started. `--worktree-only` keeps the warning.
2. Remove the stop command from the restart fallback.
3. Export `COMPOSE_PROJECT_NAME` in the `env` file.
4. Accept health addresses without a scheme when deriving `BACKEND_URL`.
5. While a stack command runs, check each Compose call with `docker compose config`, and refuse it when it uses a fixed container, volume, network or project name. External volumes and networks are allowed, because Compose never removes them.
6. Correct `run-e2e-local/SKILL.md` and the other documentation.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Set a fixed `FACTORY_HEALTH_URL` that another app answers, then run `wt_up.sh <id> demo`.
   - Pass: the script stops and names `FACTORY_HEALTH_URL`.
   - Fail: the output contains `READY`.
2. Start two worktrees, then run `wt_up.sh <first id> --reset-db`.
   - Pass: the data of the second worktree is still there.
   - Fail: its data is gone.

#### Unit tests

- `tests/test_wt_up.sh`, each fixed address: non-zero exit code.
- `tests/test_wt_up.sh`, `--restart` without a restart command: the stop command is not run.
- `tests/test_wt_up.sh`, health address without a scheme: `BACKEND_URL` has no path.
- `tests/test_wt_up.sh`, every option named in the skill files exists.

#### Integration tests

- `tests/test_wt_up_docker.sh`, two real stacks: `--reset-db` in one keeps the data of the other, and a manual `docker compose` command reaches only its own stack.
- `tests/test_wt_up_docker.sh`, fixed volume name: nothing is started.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
