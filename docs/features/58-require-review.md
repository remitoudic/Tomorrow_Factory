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

1. Open a pull request whose CI has passed, without a review.
   - Pass: GitHub blocks the merge and shows `independent-review` as expected.
   - Fail: The merge button can be used.
2. Run the review and post an approved result.
   - Pass: The merge button can be used.
   - Fail: Merging is still blocked.
3. Push another code change.
   - Pass: Merging is blocked again.
   - Fail: The merge button can still be used.

#### Unit tests

Not applicable: the status is tested together with the review commands.

#### Integration tests

- `tests/test_issue_review.sh`: the status after an approval, accepted remarks, a rejection, new code, and a report commit, and a refused status.
- `tests/test_ship_pr.sh`: the status is set before the merge.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
