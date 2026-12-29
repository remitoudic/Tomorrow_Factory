# Factory Skills

Skills in `Tomorrow_Factory` are grouped into four sequential pipeline stages:

| Directory | Stage | Responsibility |
|---|---|---|
| `01-intake/` | Intake & Specification | Stress-test requirements, gate issue acceptance criteria, and produce `docs/features/` specs |
| `02-build/` | Isolated Build | Implement specs in dedicated git worktrees and clean up merged worktree stacks |
| `03-verify/` | Verification & QA | Run validation pipelines, independent reviews by other AI models (`issue-review`), visual Playwright checks, and local/remote E2E auto-fix loops |
| `04-ship/` | Orchestration & Delivery | End-to-end orchestration (`issue-solving`) and merge/deploy gating (`issue-shipping`) |

## Authoring Rules

1. Place each skill in `skills/<stage>/<skill-name>/SKILL.md` with valid YAML frontmatter (`name`, `description`).
2. Keep skill names globally unique across all stages.
3. Never hardcode personal paths, client names, credentials, or production hosts — load project-specific values from `factory.config.env` (see [`../factory.config.example.env`](../factory.config.example.env)).
4. Run `../sync_skills.sh --check` and `../scripts/verify_sanitized.sh` after adding or editing a skill.

## Calling Factory Scripts From Skills

Skills are executed from target project directories, not from the factory checkout. Never write bare repository-relative paths like `skills/.../scripts/foo.sh` in skill commands.

- `sync_skills.sh` links [`scripts/factory`](../scripts/factory) to `~/.local/bin/factory` (overridable via `FACTORY_BIN_DIR`).
- Skill instructions invoke `factory <subcommand> [args...]` (for example `factory wt-up`, `factory clean-wt`, `factory ship-pr`, `factory build-pdf`).
- Non-executable reference or template files inside the factory repository are referenced with `$(factory path)/skills/...`.
- When adding a new script under a skill, register its subcommand in `scripts/factory` and verify with `tests/test_skill_references.py`.
