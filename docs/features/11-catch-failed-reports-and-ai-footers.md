---
title: Catch failed reports and AI footers before posting
type: bug
---

## 1. Problem

### What is wrong

Two text checks give wrong answers. The patterns were run on sample lines:

| Check | Text | Result today |
|---|---|---|
| AI attribution in `wt_preflight.sh` | `Generated with [Claude Code](...)` | Allowed, although this is a common footer |
| Failed step in `post_report.sh` | `**Ergebnis:** Nicht bestanden.` | Allowed, so a failed German report can be posted |
| Failed step in `post_report.sh` | `**Result:** Passed. The failed-login banner shows` | Blocked, although the step passed |

### What changes

AI footers are caught with or without a link, and a report's verdict is read from the start of the result line in English and German.

### Causes

- The attribution pattern expects the tool name directly after `Generated with`, so the `[` of a Markdown link prevents a match. The pattern is also duplicated for commits and PRs.
- `post_report.sh` looks for `failed` anywhere after the result label and does not know the German wording, while `ship_pr.sh` does.

## 2. Solution proposed

### Description

Preflight rejects the footer in commits and PR text. Reporting reads only the verdict word that follows `Result:` or `Ergebnis:`.

### Validation criteria

- [ ] A commit containing `Generated with [Claude Code](https://claude.com/claude-code)` makes `wt_preflight.sh` fail.
- [ ] The same text in a PR body makes `wt_preflight.sh --pr <number>` fail.
- [ ] A report with `**Ergebnis:** Nicht bestanden.` is not posted.
- [ ] A report with `**Result:** Passed. The failed-login banner shows` can be posted.
- [ ] A report with `**Result:** Failed.` is not posted.
- [ ] `post_report.sh` and `ship_pr.sh` give the same verdict for the same report.

## 3. Implementation plan

1. Allow an optional `[` before the tool name, and define the attribution pattern once for both commit and PR checks.
2. Add a `verdict` command to `post_report_lib.py` that reads the first word or phrase after the result label.
3. Use that command in both `post_report.sh` and `ship_pr.sh`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. In a test worktree, commit with the footer `Generated with [Claude Code](https://claude.com/claude-code)` and run `wt_preflight.sh <id>`.
   - Pass: It fails and names the commit.
   - Fail: It prints `PREFLIGHT OK`.
2. Run `post_report.sh` with `POST_REPORT_DRY_RUN=1` on a report that contains `**Ergebnis:** Nicht bestanden.`
   - Pass: It refuses to post.
   - Fail: It prints `DRY RUN: would post`.

#### Unit tests

- `tests/test_post_report_lib.py`: English and German passed and failed lines return the right verdict.
- `tests/test_post_report_lib.py`: a passed line that mentions `failed` returns passed.
- `tests/test_preflight.sh`: footers with and without a link are rejected, and a normal message is accepted.

#### Integration tests

- Fake `gh` returning a PR body with the linked footer: `wt_preflight.sh --pr` fails.
- The same failed report given to `post_report.sh` and `ship_pr.sh`: both reject it.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
