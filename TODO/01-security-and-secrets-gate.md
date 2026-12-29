---
title: Add automated security, SAST, dependency, and secrets gate
type: feature
---

## 1. Problem

- **What is wrong.** `wt_preflight.sh` checks commit hygiene, feature specs, and `docs/testing/` artefacts, while `verify_sanitized.sh` scans the factory repository itself, but target repositories processed by `issue-implementation`, `issue-solving`, and `issue-shipping` have no automated security gate checking PR diffs for leaked secrets, SAST vulnerabilities, vulnerable dependencies, or incompatible licenses.
- **What changes.** A dedicated `security-gate` skill and script under `skills/03-verify/` blocks PR creation and `ship_pr.sh` merges whenever high/critical security findings, leaked secrets, or blocked dependency licenses are detected in a worktree diff.
- **Causes.** The initial factory prioritized functional correctness (unit, lint, E2E, visual QA) and lacked a dedicated security stage between `02-build` and `04-ship`.

## 2. Solution proposed

- **Description.** Before committing/pushing (`wt_preflight.sh`) and before squash-merging (`ship_pr.sh`), the factory runs `security_gate.sh <issue-id>` inside the issue worktree. It runs:
  1. Diff & working-tree secret scanning (`gitleaks` when installed, with a built-in regex fallback).
  2. Language-appropriate SAST (`semgrep` / `bandit` / `eslint` security rules, configurable via `FACTORY_SAST_CMD`).
  3. Dependency vulnerability & license audit (`pip-audit` / `npm audit` / `osv-scanner`, configurable via `FACTORY_DEP_AUDIT_CMD`).
  Findings are printed in a deterministic summary and fail with exit code `1` on any `HIGH` or `CRITICAL` issue unless matched by an explicit, audited ignore entry with expiry date.
- **Validation criteria.**
  - [ ] Given a worktree diff containing a synthetic API key or private key header, `security_gate.sh` exits non-zero and names the file and line without printing the secret value.
  - [ ] Given a worktree with a failing `FACTORY_SAST_CMD` or `FACTORY_DEP_AUDIT_CMD`, `ship_pr.sh --dry-run` reports `FAIL SECURITY` and refuses to merge.
  - [ ] Given a clean diff with passing SAST and dependency checks, `security_gate.sh` exits `0` and logs `SECURITY OK`.
  - [ ] Expired entries in `.factory-security-ignore` cause a failure instead of silently suppressing findings.

## 3. Implementation plan

1. Add optional config keys to `factory.config.example.env` (`FACTORY_SECRET_SCAN_CMD`, `FACTORY_SAST_CMD`, `FACTORY_DEP_AUDIT_CMD`, `FACTORY_SECURITY_FAIL_LEVEL=HIGH`).
2. Create `skills/03-verify/security-gate/SKILL.md` and `skills/03-verify/security-gate/scripts/security_gate.sh` (macOS bash 3.2 compatible) that sources `scripts/factory_env.sh`.
3. Reuse the patterns and the redacted output of `scripts/verify_sanitized.sh`, so that matched secrets are masked (`[REDACTED]`) in stdout and CI logs.
4. Integrate `security_gate.sh` into `wt_preflight.sh` (fast secret + SAST check) and `ship_pr.sh` (full security gate).
5. Register `security-gate` in `factory.manifest.yaml`.

```mermaid
flowchart LR
    B["Worktree Diff"] --> S1["Secret Scanner"]
    S1 --> S2["SAST Runner"]
    S2 --> S3["Dependency and License Audit"]
    S3 --> D{"High or Critical Findings?"}
    D -- Yes --> F["Exit 1: Block PR and Merge"]
    D -- No --> P["Exit 0: SECURITY OK"]
```

## 4. Testing strategy

#### Manual testing

1. Run `security_gate.sh` against a clean temporary git worktree -> visible pass: prints `SECURITY OK` and exits `0` -> visible fail: non-zero exit or unhandled tool error.
2. Stage a synthetic test token in a temporary worktree and run `security_gate.sh` -> visible pass: exits `1`, identifies file/line, and masks the token string -> visible fail: exits `0` or echoes raw token.

#### Unit tests

- `tests/test_security_gate.sh`: tests secret redaction, `.factory-security-ignore` expiry parsing, and severity threshold filtering (`LOW`/`MEDIUM` warn vs `HIGH`/`CRITICAL` fail).

#### Integration tests

- Run `wt_preflight.sh <id>` and `ship_pr.sh <id> --dry-run` against a temporary git repository configured with a mock failing `FACTORY_SAST_CMD` and confirm both gates block cleanly.

#### End-to-end tests

- Not applicable: `security-gate` is a CLI/CI pipeline gate with no browser UI.
