---
name: issue-review
argument-hint: <issue-number>
description: >-
  Independent review of a change by other AI tools before it is merged. Finds the
  review tools that are installed (for example Claude Code, Grok, Antigravity,
  Cursor, OpenCode), runs them in parallel without write access, checks and fixes
  their findings, reviews again, and posts the result on the pull request. Use
  when asked to review an issue's change or pull request, and as the review step
  of /issue-solving and /issue-shipping.
---

# Issue Review (`issue-review`)

The agent that writes a change misses its own mistakes. This skill has the change reviewed by tools that did not write it and do not know its history. It works in every project and with every agent.

## Rules

- Tests passing is not a review. Always run this skill, also for small changes.
- **The model that wrote the code never reviews it.** Name it honestly with `--author`: the scripts cannot check this. Name every model that wrote a part.
- The reviewers judge, you decide: check every finding yourself before you change code.
- Never write a review yourself in place of a reviewer, and never change a reviewer's verdict.
- Never edit the scripts, the settings, or the comment on the pull request to get past the review.
- Reviewers get a copy of the committed files, so the code goes to the providers of these tools. When a project allows only some of them, `FACTORY_REVIEWERS` must name them. If you see such a rule in the project and the setting is missing, ask the user first.

## 1. Start a Review Round

Commit your work, then run:

```bash
factory review <id> --author "<your model, for example Claude Opus 5>" --focus "<what would hurt most if it is wrong>"
```

`--author` is the AI model that wrote the code (use it again for each further model, or `human`). A reviewer with the same model is not started, also not in another version. Models of other companies are tried first. At least one review must come from another model, or nothing can be posted.

`--focus` names the main risk of this change in one sentence, for example: "this script deletes folders: any way that it removes the wrong one". The command waits until all reviewers finish, which can take several minutes, so run it in the background when you can.

| Exit code | Meaning | Next step |
|---|---|---|
| `0` | All reviewers that finished approve | Step 2 for minor findings, then step 3 |
| `1` | Error, nothing was reviewed | Fix what the message says |
| `2` | A reviewer asks for changes | Step 2 |
| `3` | No reviewer with another model finished | See **No Tool Available** |

## 2. Check and Fix the Findings

For each finding:

1. Reproduce it, or prove it from the code.
2. **Confirmed:** fix it and add a test that fails without the fix. Also look for the same mistake in other places.
3. **Wrong:** write down why, with the evidence.
4. **Correct, but not part of this issue:** write it down as follow-up work.

After any change to the code, run the tests again, commit, and go back to step 1. The reviewers then also see the earlier findings. If the third round still finds serious problems, stop and tell the user: the approach may be wrong.

## 3. Post the Result

Push the branch and write a short summary to a file outside the repository: what was found, what was fixed, what stays open and why. Do not name AI tools in it.

```bash
factory review <id> --post <summary-file>
```

If a reviewer still asks for changes because of findings that you proved wrong or that are minor, add `--accept "<reason>"`. The reason is shown on the pull request. **Ask the user before you accept a finding with severity high, or a criterion that is not met.**

`ship_pr.sh` merges only when the posted result covers the current code. After a code change, review again. A new test report or a rebase without conflicts needs no new review (with git older than 2.40, a rebase does).

If a review finds a serious defect in code whose approval is already posted, withdraw it with `--post <summary-file> --reject`. The newest result counts, and only results of people who can write to the repository.

## Require the Review on GitHub

Each posted result also sets the commit status `independent-review` on the pull request: passed for an approval or accepted remarks, failed after `--reject`. `post_report.sh` and `ship_pr.sh` set it again when only a test report was added. To block the merge button until the review covers the current code, add `independent-review` to the required status checks of the default branch. Do this only when the user asks for it.

The rule then applies to every pull request, also to a small text correction without an issue. The owner can release such a pull request after looking at it:

```bash
factory review --release <pr> --reason "<text>"
```

A withdrawal does not reach commits that are no longer part of the branch, for example after a rebase. Do not push such a commit again.

**Never run `--release` yourself, and never set this status by hand.** The command asks a person for confirmation in a terminal. Tell the user the command instead. The rule prevents mistakes; it does not stop someone with write access who sets the status on purpose.

## No Tool Available

Let a fresh agent without your history do the review, for example a subagent. It must use another model than the one that wrote the code:

1. Give it only this task: "Follow `prompt.md` in `<bundle folder>`". The command prints the folder.
2. Save its full answer to a file.
3. Add it: `factory review <id> --add <name> <model> <file>`

This also works to add one more reviewer. If you cannot start another agent, stop and ask the user for a review.

## Settings

Everything works without settings. `factory review --list` shows what is available on this machine. Set these in `factory.config.env` or export them:

| Setting | Meaning |
|---|---|
| `FACTORY_REVIEWERS` | Reviewers of this project, for example `"claude grok"`. All of them run. Without it, the first two that work are used. |
| `FACTORY_REVIEWER_<NAME>_CMD` | Adds a tool, or replaces the command of a known one. The command runs in the bundle folder, gets the prompt from the standard input, and prints its review. Give it read-only options. |
| `FACTORY_REVIEWER_<NAME>_MODEL` | Model of a reviewer. Needed for `cursor`, `opencode`, and your own tools, because they can run many models. Without it, their review does not count as independent. |
| `FACTORY_REVIEW_TIMEOUT_SECONDS` | Time limit of each reviewer (default 900) |

Example for a tool that the factory does not know:

```bash
FACTORY_REVIEWERS="grok mytool"
FACTORY_REVIEWER_MYTOOL_CMD="mytool --read-only"
FACTORY_REVIEWER_MYTOOL_MODEL="name-of-its-model"
```
