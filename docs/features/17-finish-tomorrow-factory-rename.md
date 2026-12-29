---
title: Finish the rename to Tomorrow Factory in all files
type: feature
---

## 1. Problem

### What is wrong

The project is now called Tomorrow Factory, but the old name `Remus007_Code_Factory` is still in eight files:

- `README.md` (repository structure)
- `factory.manifest.yaml`
- `factory.config.example.env`
- `docs/ARCHITECTURE.md`
- `skills/README.md`
- `scripts/factory_env.sh`
- `TODO/03-repo-onboarding-and-ci-bootstrap.md`
- `TODO/06-dependency-and-tech-debt-maintenance.md`

The README's file list also leaves out `scripts/factory_env.sh`, which most scripts depend on, and `create-issue-gate` mentions a workflow, `closed-loop-delivery`, that is not in this repository.

### What changes

One project name is used everywhere, and the documentation lists only what exists.

### Causes

The rename commit did not cover these files. The reason is unknown.

## 2. Solution proposed

### Description

A reader sees one name and can find every file and skill the documentation mentions.

### Validation criteria

- [ ] Searching the repository for `Remus007` returns no results.
- [ ] The README's file list includes `scripts/factory_env.sh`.
- [ ] `create-issue-gate` refers only to skills in this repository.
- [ ] The existing CI checks still pass.

## 3. Implementation plan

1. Replace the old name in the eight files.
2. Add `scripts/factory_env.sh` to the README's file list.
3. Replace `closed-loop-delivery` with `issue-solving` in `create-issue-gate/SKILL.md`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Search for `Remus007` on the repository's GitHub page.
   - Pass: There are no results in the code.
   - Fail: A file still contains the old name.
2. Compare the README's file list with the `scripts/` folder.
   - Pass: Both scripts are listed.
   - Fail: `factory_env.sh` is missing.
3. Open `create-issue-gate/SKILL.md` and look up the workflow named under Handoff to Execution.
   - Pass: The named skill exists in `skills/`.
   - Fail: The named skill does not exist.

#### Unit tests

Not applicable: only text changes.

#### Integration tests

- The existing CI workflow passes, including the manifest path check.

#### End-to-end tests

Not applicable: the change has no user interface.
