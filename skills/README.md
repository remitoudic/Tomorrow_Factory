# Factory Skills

Skills in `Remus007_Code_Factory` are grouped into four sequential pipeline stages:

| Directory | Stage | Responsibility |
|---|---|---|
| `01-intake/` | Intake & Specification | Stress-test requirements, gate issue acceptance criteria, and produce `docs/features/` specs |
| `02-build/` | Isolated Build | Implement specs in dedicated git worktrees and clean up merged worktree stacks |
| `03-verify/` | Verification & QA | Run validation pipelines, visual Playwright checks, and local/remote E2E auto-fix loops |
| `04-ship/` | Orchestration & Delivery | End-to-end orchestration (`issue-solving`) and merge/deploy gating (`issue-shipping`) |

## Authoring Rules

1. Place each skill in `skills/<stage>/<skill-name>/SKILL.md` with valid YAML frontmatter (`name`, `description`).
2. Keep skill names globally unique across all stages.
3. Never hardcode personal paths, client names, credentials, or production hosts — load project-specific values from `factory.config.env` (see [`../factory.config.example.env`](../factory.config.example.env)).
4. Run `../sync_skills.sh --check` and `../scripts/verify_sanitized.sh` after adding or editing a skill.
