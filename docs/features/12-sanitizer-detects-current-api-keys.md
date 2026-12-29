---
title: Detect current API key formats without printing them
type: bug
---

## 1. Problem

### What is wrong

`verify_sanitized.sh` misses common key formats. Synthetic keys starting with `sk-ant-` and `sk-proj-` were not detected. From reading the pattern list, there is also no rule for Google API keys, Slack tokens, or generic password assignments.

When it does find a secret, it prints up to 120 characters of that line. In this public repository, CI logs are public too, so the check would repeat the secret there.

### What changes

Current key formats are detected, and the output shows where a secret is without showing it.

### Causes

The `sk-` pattern allows only letters and digits after the prefix, so the next hyphen ends the match. Findings are stored and printed as the raw line.

## 2. Solution proposed

### Description

A finding shows the file, line number, and type, with the value replaced by `[REDACTED]`.

### Validation criteria

- [ ] Synthetic keys with the prefixes `sk-ant-` and `sk-proj-` are reported.
- [ ] Synthetic Google API keys and Slack tokens are reported.
- [ ] No part of a matched secret appears in the output.
- [ ] The current repository still passes the scan.
- [ ] The CI workflow runs the scanner's tests.

## 3. Implementation plan

1. Allow hyphens and underscores in the `sk-` pattern, and add patterns for Google and Slack keys.
2. Store only the file, line, and type of each finding, and print `[REDACTED]`.
3. Build the synthetic test keys at run time, so that the test files do not trigger the scanner.
4. Reuse the patterns and redaction in the target-project gate planned in `TODO/01-security-and-secrets-gate.md`.

## 4. Testing strategy

#### Manual testing

Run these in a disposable test repository, never in production.

1. Add a made-up key starting with `sk-ant-` to a scratch file in the repository and run `./scripts/verify_sanitized.sh`. Delete the file afterwards.
   - Pass: It fails with the file, line, and `[REDACTED]`.
   - Fail: It passes, or prints the made-up key.

#### Unit tests

- `tests/test_verify_sanitized.sh`: each supported key format is detected.
- `tests/test_verify_sanitized.sh`: the output does not contain the synthetic key.
- `tests/test_verify_sanitized.sh`: ordinary words containing `sk-` are not reported.

#### Integration tests

- The full scan on the repository exits `0`.
- The CI workflow runs the scanner tests and fails when one fails.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
