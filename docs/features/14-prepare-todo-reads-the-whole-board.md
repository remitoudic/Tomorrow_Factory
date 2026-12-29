---
title: Read every ticket from large project boards
type: bug
---

## 1. Problem

### What is wrong

`fetch_todo_items.py` reads only the first 100 items of a GitHub Project and gives no warning when there are more. TODO tickets beyond that point are silently missed. If the main request fails, the fallback command uses the GitHub CLI default of 30 items.

This comes from reading the code; it was not tested against a large board.

### What changes

All tickets are read, whatever the size of the board. If that is not possible, the script says the list is incomplete.

### Causes

The GraphQL query asks for `items(first: 100)` without `pageInfo` or a cursor. The fallback calls `gh project item-list` without `--limit`.

## 2. Solution proposed

### Description

The script requests pages until none are left, then filters the TODO tickets.

### Validation criteria

- [ ] A board with 250 items returns all matching TODO tickets.
- [ ] A board with fewer than 100 items gives the same output as before.
- [ ] If a later page fails, the script exits non-zero instead of returning a partial list as complete.
- [ ] The fallback either reads all items or prints a warning that the list may be incomplete.

## 3. Implementation plan

1. Add `pageInfo { hasNextPage endCursor }` and an `$after` variable to the query.
2. Loop over the pages and collect the items before filtering.
3. Pass a high `--limit` to the fallback, and warn when the number of returned items reaches it.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Run `fetch_todo_items.py --url <project URL> --all-statuses` on a board with more than 100 items and count the results.
   - Pass: The count matches the board.
   - Fail: The count stops at 100.

#### Unit tests

- `tests/test_fetch_todo_items.py`: three mocked pages return the items of all three.
- `tests/test_fetch_todo_items.py`: a single page makes one request.
- `tests/test_fetch_todo_items.py`: an error on page two exits non-zero.
- `tests/test_fetch_todo_items.py`: a fallback result that reaches the limit prints a warning.

#### Integration tests

- Fake `gh` command serving two pages: the script's JSON output contains the TODO tickets from both.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
