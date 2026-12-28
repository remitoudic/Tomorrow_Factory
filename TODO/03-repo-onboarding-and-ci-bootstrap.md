---
title: Add automated repository onboarding and CI bootstrap skill
type: feature
---

## 1. Problem

- **What is wrong.** Adopting `Remus007_Code_Factory` in a new repository currently requires a developer to manually inspect the stack, copy `factory.config.example.env` to `factory.config.env`, populate test/build/health commands, create `docs/features/`, and write baseline CI workflows by hand.
- **What changes.** A `repo-bootstrap` skill under `skills/01-intake/` (or pre-intake) inspects any repository, detects its languages, package managers, test runners, Docker/Compose setup, and GitHub default branch, generates a tailored `factory.config.env`, verifies every configured command works, and optionally scaffolds baseline GitHub Actions CI workflows.
- **Causes.** The factory config contract was recently extracted from a single-project setup and has not yet been paired with an automated onboarding wizard.

## 2. Solution proposed

- **Description.** Running `/repo-bootstrap` inside a target repository:
  1. Scans top-level manifests (`package.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `docker-compose*.yml`, `playwright.config.*`, `.github/workflows/*`).
  2. Proposes a concrete `factory.config.env` mapping (`FACTORY_REPO_SLUG`, `FACTORY_DEFAULT_BRANCH`, `FACTORY_STACK_UP_CMD`, `FACTORY_LINT_CMD`, `FACTORY_BACKEND_TEST_CMD`, `FACTORY_FRONTEND_TEST_CMD`, `FACTORY_E2E_CMD`).
  3. Dry-runs read-only checks (`lint`, unit test `--help` or smoke run) to confirm commands resolve without missing binaries.
  4. Creates `docs/features/` and `tests/e2e/` placeholders if missing and optionally opens a PR adding `.github/workflows/ci.yml` and `factory.config.example.env` (never committing real secrets).
- **Validation criteria.**
  - [ ] Given a Python + FastAPI + React/Playwright repository, `detect_stack.py` emits valid `factory.config.env` values matching existing scripts in `pyproject.toml` and `package.json`.
  - [ ] Given an unrecognized or multi-monorepo setup, the skill surfaces explicit **Open choices** instead of guessing commands.
  - [ ] Generated `factory.config.env` is gitignored by default and never contains real secrets or personal paths.
  - [ ] `wt_state.sh` and `wt_test.sh` run cleanly against the newly bootstrapped repository.

## 3. Implementation plan

1. Create `skills/01-intake/repo-bootstrap/SKILL.md` documenting the stack discovery, dry-run validation, and PR scaffolding workflow.
2. Create `skills/01-intake/repo-bootstrap/scripts/detect_stack.py` to inspect repository files and output structured JSON + draft `factory.config.env`.
3. Add baseline CI workflow templates under `skills/01-intake/repo-bootstrap/templates/` (Node, Python, full-stack Docker + Playwright).
4. Add `factory.config.env` `.gitignore` verification so onboarding refuses to leave local overrides tracked in git.
5. Register `repo-bootstrap` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    R["Target Repository"] --> D["detect_stack.py"]
    D --> C["Generate Draft factory.config.env"]
    C --> V["Smoke-Check Lint and Test Commands"]
    V --> W["Scaffold docs/features and Optional CI PR"]
```

## 4. Testing strategy

#### Manual testing

1. Run `detect_stack.py` against a sample Node/Playwright repo and a sample Python/pytest repo -> visible pass: accurate commands printed for each stack -> visible fail: empty or mismatched commands.
2. Run `wt_up.sh 1 demo --worktree-only` in the bootstrapped repo -> visible pass: worktree and `env` created using the generated `factory.config.env` -> visible fail: config load error.

#### Unit tests

- `tests/test_detect_stack.py`: fixture tests covering Python (`pyproject.toml`/`pytest`), Node (`package.json`/`vitest`/`playwright`), Go (`go.mod`), and ambiguous monorepo layouts.

#### Integration tests

- End-to-end CLI test creating a temporary git repo with `package.json`, running `detect_stack.py` to write `factory.config.env`, and verifying `scripts/factory_env.sh` loads every generated variable.

#### End-to-end tests

- Not applicable: repository onboarding is a local CLI/workflow setup task without a browser UI.
