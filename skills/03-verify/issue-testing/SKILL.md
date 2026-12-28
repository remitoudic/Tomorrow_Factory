---
name: issue-testing
description: >-
  Read the Manual testing section of a docs/features file, run those checks
  against the isolated worktree application, capture screenshots for each step,
  and generate a PDF and markdown verification report. When every step passes,
  post the report with attached screenshots on the GitHub issue. Use when the
  user asks for issue-testing, manual testing, or visual verification of a
  feature.
---

# Issue Testing (`issue-testing`)

Run the **Manual testing** steps from `${FACTORY_SPEC_DIR:-docs/features}/<id>-<slug>.md` against the issue worktree's isolated stack started via `skills/04-ship/issue-solving/scripts/wt_up.sh <id>`.

Source the worktree environment file (`source "${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}/<id>/env"`) before running scripts so `BASE_URL` / `FACTORY_APP_URL`, `BACKEND_URL` / `FACTORY_HEALTH_URL`, and `WT_LOG_DIR` are populated. Never run manual test mutations against production.

## 1. Read the Manual Steps

Open the feature specification (`${FACTORY_SPEC_DIR:-docs/features}/<id>-<slug>.md`) and extract only the `#### Manual testing` list. Each interactive verification step becomes one test case in `cases.json` (kept inside `$WT_LOG_DIR` or a scratch directory, never committed to the repository).

- Output directory (`outDir`): `docs/testing/issue_<id>_manual_checks`
- Report slug: `issue-<id>`
- Screenshot filenames: `step1.png`, `step2.png`, ...

## 2. Capture Screenshots

Adapt `scripts/ui_checks.template.mjs` in a scratch location for your target application's routes and selectors, then run it from the worktree root with `node` or `bun`:

```bash
node <scratchpad>/ui_checks.mjs <id>
```

- Uses `FACTORY_APP_URL` / `BASE_URL` as the target URL and `FACTORY_TEST_USER_EMAIL` / `FACTORY_TEST_USER_PASSWORD` from `factory.config.env` for ephemeral QA logins.
- Saves `stepN.png` into `docs/testing/issue_<id>_manual_checks/` and writes `$WT_LOG_DIR/pages.json` (untracked).
- Keep only `report.md`, `issue-<id>.pdf`, and `step*.png` inside `docs/testing/issue_<id>_manual_checks/`.

## 3. Judge Screenshots & Build PDF + `report.md`

Inspect every captured screenshot against its `expect` criterion. Update each entry's `note` in `$WT_LOG_DIR/pages.json` starting with `Passed.` or `Failed.`, then generate both the PDF and `report.md`:

```bash
python3 skills/03-verify/issue-testing/scripts/build_pdf.py \
  --write-report "docs/testing/issue_<id>_manual_checks/report.md" \
  < "$WT_LOG_DIR/pages.json"
```

- Notes starting with `Passed` render green in the PDF; notes starting with `Failed` render red.
- `--write-report` refuses to run on `${FACTORY_DEFAULT_BRANCH:-main}` and automatically generates a branch-aware GitHub blob link for `issue-<id>.pdf` plus repo-relative screenshot references.

## 4. Commit, Push & Post Comment (Only When All Steps Pass)

### Critical Image & Link Rules
1. **Never hardcode default branch (`main`) links** — feature-branch artefacts do not exist on `main` prior to merge, and raw links fail on private repositories.
2. **Always upload screenshots with `gh --attach`** — `report.md` references repo-relative paths (`![1. Step Title](docs/testing/issue_<id>_manual_checks/step1.png)`), and `skills/04-ship/issue-solving/scripts/post_report.sh` uploads them via `gh issue comment --attach` and normalizes display widths (`width="420"` desktop / `width="390"` mobile).
3. **Never use auto-closing keywords** (`Closes #`, `Fixes #`, `Resolves #`) and **never alter issue status**.
4. **Never send reports, PDFs, or screenshots by email.**

### Posting
Commit and push `docs/testing/issue_<id>_manual_checks/` to the feature branch first, then run:

```bash
skills/04-ship/issue-solving/scripts/post_report.sh <id> "docs/testing/issue_<id>_manual_checks"
```

- If any step failed, **do not post** the issue comment — commit and push the report with the failed verdicts to the branch and report which step failed.
- If a verification comment already exists on the issue, pass `--update` (when it is your latest comment) or `--force-new`.

### Standard `report.md` Template

```markdown
## Manual Verification for Issue #<number>

All steps passed.

**Verification PDF:** [issue-<number>.pdf](https://github.com/<owner>/<repo>/blob/<current-branch>/<outDir>/issue-<number>.pdf) (contains all steps and screenshots).

---

### 1. Step Title
- **Action:** <Description of test action>
- **Expected:** <Expected observable behavior>
- **Result:** Passed.

![1. Step Title](<outDir>/step1.png)
```
