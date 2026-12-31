---
title: Require the independent review on GitHub before a merge
type: feature
---

## 1. Problem

### What is wrong

The merge button on GitHub becomes available when CI has passed, also when the independent review is not finished or asks for changes. Three pull requests were merged this way before their last corrections were in. Only `ship_pr.sh` checks the review.

### What changes

GitHub itself blocks the merge until the independent review covers the current code of the pull request.

### Causes

The review result is only a comment. GitHub rules can require a check or a commit status, but not a comment.

## 2. Solution proposed

### Description

The factory reports the result as the commit status `independent-review` on the newest commit of the pull request: passed when the review is approved or its remarks are accepted, failed when it asks for changes. The status is set when a result is posted, when a test report is posted, and by `ship_pr.sh`. The ruleset "Protect main" requires it.

### Validation criteria

- [ ] After an approved review, the newest commit has the status `independent-review` with the result "success".
- [ ] After a review that asks for changes, GitHub blocks the merge. After a withdrawal, the status is "failure".
- [ ] After a new commit with other code, GitHub blocks the merge until there is a new review.
- [ ] After a commit that only adds the test report, the status can be set again without a new review.
- [ ] A project that does not require the status works as before.
- [ ] The owner can release a pull request without a review with one command. The command needs a person at a terminal and only counts for the commit that was shown.
- [ ] Without permission to set a status, the command says so, and the posted result stays valid.

## 3. Implementation plan

1. Add an action to `review.sh` that reads the review result of the newest commit and sets the commit status.
2. Call it after posting a result, after posting a test report, and in `ship_pr.sh`.
3. Describe the status and the rule in `SKILL.md` of `/issue-review`.
4. Add a command with which the owner releases a pull request without a review, for example a small text correction without an issue. The owner decided this.
5. After the merge, add the status to the required checks of `main`.

## 4. Testing strategy

#### Manual testing

Steps 1 to 4 run in a test repository with a simulated GitHub. Step 5 runs on GitHub after the merge, because the rule can only be switched on then.

1. Post an approved review.
   - Pass: The status `independent-review` of the newest commit is "success".
   - Fail: There is no status, or another one.
2. Withdraw the approval.
   - Pass: The status is "failure".
   - Fail: The status stays "success".
3. Release a pull request without a terminal, as an agent would.
   - Pass: The command refuses, and no status is set.
   - Fail: The pull request is released.
4. Release a pull request in a terminal and type its number.
   - Pass: The command shows the changed files first and then sets the status "success" for this commit.
   - Fail: The files are not shown, or no status is set.
5. Require the status on `main` and open a pull request whose CI has passed, without a review.
   - Pass: GitHub blocks the merge until the status is set.
   - Fail: The merge button can be used.

#### Unit tests

Not applicable: the status is tested together with the review commands.

#### Integration tests

- `tests/test_issue_review.sh`: the status after an approval, accepted remarks, a rejection, new code, and a report commit, and a refused status.
- `tests/test_ship_pr.sh`: the status is set before the merge.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
