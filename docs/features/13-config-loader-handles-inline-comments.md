---
title: Read settings correctly when they have inline comments
type: bug
---

## 1. Problem

### What is wrong

A comment after a value in `factory.config.env` becomes part of the value. Reproduced: `FACTORY_DEFAULT_BRANCH="develop" # base` is loaded as `"develop" # base`, including the quotes. Git commands then use a branch that does not exist.

The loader also accepts setting names that are not valid. The name is then used inside `eval`.

### What changes

Values are read as they would be in a normal shell env file, and invalid names are rejected with a message.

### Causes

- `factory_load_env` removes quotes only when the closing quote is the last character on the line.
- The name check `[A-Za-z_][A-Za-z0-9_]*` is a shell wildcard, not a regular expression. It checks the first two characters and accepts anything after them.

## 2. Solution proposed

### Description

The loader takes the text inside the quotes and ignores a trailing comment. It skips an invalid name and prints a warning with the line number.

### Validation criteria

- [ ] `KEY="develop" # base` loads as `develop`.
- [ ] `KEY=develop # base` loads as `develop`.
- [ ] `KEY="a # b"` loads as `a # b`.
- [ ] A name containing anything other than letters, digits, and underscores is skipped with a warning and never reaches `eval`.
- [ ] Every value in `factory.config.example.env` loads unchanged.

## 3. Implementation plan

1. Parse quoted values up to the closing quote, and cut unquoted values at a space followed by `#`.
2. Check names with `case "$key" in *[!A-Za-z0-9_]*|[0-9]*|"")`.
3. Replace the `eval` lookup with a form that works in bash 3.2 without evaluating the name, such as `printenv` for exported settings.
4. Describe the accepted format at the top of `factory.config.example.env`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. In a test repository, set `FACTORY_DEFAULT_BRANCH="main" # base` and run `wt_state.sh 1`.
   - Pass: The `commits:` line refers to `origin/main`, or to `main` when there is no remote.
   - Fail: The branch name contains quotes or `# base`.

#### Unit tests

- `tests/test_factory_env.sh`: quoted, unquoted, and commented values load as listed above.
- `tests/test_factory_env.sh`: an invalid name is skipped with a warning.
- `tests/test_factory_env.sh`: a name containing `$(...)` does not run the command.
- `tests/test_factory_env.sh`: all example values load unchanged.

#### Integration tests

- Temporary repository with a commented default branch: `wt_up.sh --worktree-only` creates the worktree from the right branch.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
