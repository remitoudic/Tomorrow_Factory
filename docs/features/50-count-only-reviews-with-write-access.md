---
title: Count only reviews by people with write access
type: bug
---

## 1. Problem

### What is wrong

The merge gate of `ship_pr.sh` can accept a review that must not count:

- In a repository of an organization, every member of the organization counts as a reviewer, also without write access. A comment with the review marker is enough to open the gate.
- When an approval is withdrawn with `--reject` while another approval is being posted, the approval can arrive last. The withdrawal is then lost.

### What changes

Only people who can change the repository can post a review that counts, and a withdrawal is never overtaken by an approval that started earlier.

### Causes

`review_status` in `wt_lib.sh` uses the author association of a comment. `MEMBER` means membership in the organization and says nothing about access to the repository. `review.sh` skips its lock for a withdrawal, so both posts can run at the same time.

## 2. Solution proposed

### Description

The gate asks GitHub for the permission of each person who posted a review marker and counts only `admin` and `write` (GitHub reports `maintain` as `write`). When the permission cannot be read, the review does not count, and the gate stays closed. Posting a result, also a withdrawal, takes a short lock of its own, so that the comments arrive in the order in which they were started.

### Validation criteria

- [ ] An approval by a person with `read` or no permission does not count, whatever their author association is.
- [ ] An approval by a person with `write` or `admin` permission counts.
- [ ] When GitHub does not return the permission, the gate blocks and says that the review could not be read.
- [ ] A withdrawal that starts while an approval is being posted is the last comment.
- [ ] A withdrawal does not wait for a running review round.
- [ ] A person without write access cannot post a result, also not a withdrawal, and the command says why.
- [ ] A lock of a post that was stopped does not block the next one.

## 3. Implementation plan

1. Read the login of each comment with a marker in `review_status`, and look up its permission with the collaborators API.
2. Add a post lock to `review.sh`. A post waits for a limited time and then stops with a clear message.
3. Update `SKILL.md` of `issue-review` and `issue-shipping` where they describe who can post a review.

## 4. Testing strategy

#### Manual testing

Run this in a disposable test repository with a simulated GitHub.

1. Add an approval of an organization member with `read` permission and run `ship_pr.sh 1 --dry-run`.
   - Pass: The `REVIEW` gate says that there is no independent review.
   - Fail: The gate is open.
2. Give the same person `write` permission and run it again.
   - Pass: The `REVIEW` gate is open.
   - Fail: The gate still blocks.
3. Start posting an approval that takes a few seconds, and withdraw it in a second terminal.
   - Pass: The withdrawal is posted last.
   - Fail: The approval is posted last.

#### Unit tests

- `tests/test_ship_pr.sh`: the permissions from the validation criteria, and a permission that cannot be read.

#### Integration tests

- `tests/test_issue_review.sh`: a withdrawal during a slow post, a withdrawal during a review round, and a lock that was left behind.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
