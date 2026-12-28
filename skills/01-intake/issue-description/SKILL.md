---
name: issue-description
description: >-
  Write an issue description as a markdown file from rough notes, voice
  dictation, error logs, screenshots, or feature ideas. The file has four
  sections: the problem and its causes, the proposed solution with
  validation criteria, an implementation plan, and a testing strategy
  (manual testing, unit tests, integration tests, end-to-end tests). Use
  when the user asks to write an issue description, a feature description, a
  bug report, or a docs/features issue description.
---

# Issue descriptions

Write one local markdown file. Do not run `gh issue create` unless the user explicitly asks to open the GitHub issue.

## Steps

1. List the facts stated in the notes, the conversation, or a file you read.
2. Write the four sections below. Drop a subsection you cannot fill. Do not add other top-level sections.
3. Save the file and run the checklist.

## Facts

- Write in the language of the source notes. When the notes and the request differ, use the language of the request.
- Do not invent the product, version, region, user, or cause. A cause you concluded is marked `Inferred:` and names what it is based on.
- An open choice has two or more readings that change the behavior, the scope, or a validation check. Put it under Open choices in the implementation plan. Do not pick the reading.
- Redact tokens, passwords, API keys, emails, phone numbers, postal addresses, VAT IDs, and customer names. Placeholders: `[TOKEN]`, `[EMAIL]`, `[PHONE]`, `[ADDRESS]`, `[VAT]`, `[CUSTOMER]`.

## File

Save to `docs/features/<issue-id>-short-description.md`. The GitHub issue number goes first, then a hyphen, then the slug, for example `docs/features/300-health-boundary-too-sensitive.md`. Use the number from the notes or from the issue the user pointed at. Do not invent a number. If no issue number is known, omit the `<issue-id>-` segment.

Use a lowercase ASCII kebab-case slug, under 60 characters. The issue id is digits only and is not part of that slug.

Start every file with:

```yaml
---
title: Short scannable title
type: bug
---
```

- `type` is `bug` or `feature`.
- The title is 5–12 words and names the outcome.

## Sections

Keep this order. These are the only top-level sections.

### 1. Problem

Explain what is wrong, what this change must make different, and why it happens.

- **What is wrong.** The current behavior, in the order a reader can follow.
- **What changes.** The behavior this work must make different. Not a file list.
- **Causes.** Only a cause the source states, or an `Inferred:` cause with its basis. If the cause is unknown, write `Unknown`.

### 2. Solution proposed

- **Description.** What the user or the system does after the change, in order. Observable behavior, not the file edits.
- **Validation criteria.** One pass/fail check per line. "Improve the reply" is not a criterion. "The intent question is not asked again after the person says there is no plan" is.

### 3. Implementation plan

Numbered steps a developer can follow. Ground every step in a stated fact or a stated constraint. A step that needs an open reading ends with `Depends on: <choice heading>` and does not pick the reading.

Add **Open choices** here when any exist. Each choice is its own heading and states what is unclear, why it changes a behavior or a check, and the readings still open.

Add a diagram when the change has a branch, a sequence of turns, or more than one component. Use a Mermaid flowchart or sequence diagram. Skip it when the change is one straight step. A branch that is not decided is labeled open. Do not draw it as the chosen path.

Mermaid diagrams must be strictly valid for GitHub rendering:
- Never use curly braces `{}` or square brackets `[]` inside link labels `|...|` (e.g. use `:id` or `id` instead of `{id}`).
- Always double-quote node labels and decision texts containing special characters, punctuation, or spaces: e.g. `node["Text (Details)"]`, `decision{"Is caller admin?"}`.
- Never use raw HTML tags or unescaped angle brackets (`<select>`, `<input>`, `<tag>`) inside node or link labels; use plain text instead (e.g. `Dropdown select`).

### 4. Testing strategy

This section is required and always has these four subsections, in this order. Every validation criterion from section 2 is covered by at least one of them.

#### Manual testing

The test a tester runs in the product. Numbered steps. Each step says what the person does, then the visible pass, then the visible fail. Name the screen, the words they type, and the control they click.

Do not write this subsection as selectors, element ids, spec file paths, or an instruction to add an automated scenario.

Say where the tester runs the test when the notes restrict it, including a ban on production.

#### Unit tests

The tests of single functions, components, or modules without running services. One line per test: what it checks and the expected result. Name the planned test file when the repository convention makes the path clear (for example `services/backend/tests/test_issue_<issue-id>_<slug>.py`).

#### Integration tests

The tests where several parts work together without a browser: API endpoint plus database, backend plus email provider, workflow plus activity. One line per test: the input, the parts involved, and the expected result. If the change touches only one part, write `Not applicable:` and the reason.

#### End-to-end tests

The automated browser tests of the whole running app. One line per scenario: the user path and the expected result. Name the planned spec file (for example `tests/e2e/issue_<issue-id>_<slug>.spec.ts`), and list existing specs that must be rerun because the change touches their flow. If the change has no user-visible part, write `Not applicable:` and the reason.

Plan the automated tests; do not claim they already exist. Name an existing test only when you have seen it in the repository.

## Checklist

- The file has only the four sections, in that order
- Title is 5–12 words
- No invented product, version, region, or cause
- Each inference is marked `Inferred:`
- Secrets and customer data are redacted
- Validation criteria can pass or fail
- A plan step that needs an open reading is marked `Depends on:` and does not choose it
- A diagram is present only when the change branches, sequences, or crosses components
- Any Mermaid diagram follows GitHub-safe syntax (quoted labels, no `{}` in link labels `|...|`, no raw HTML tags like `<select>`)
- Testing strategy has four subsections in order: Manual testing, Unit tests, Integration tests, End-to-end tests
- Manual testing is a human test: each step has an action, a visible pass, and a visible fail
- Unit, integration, and end-to-end tests each list concrete tests with an expected result, or say `Not applicable:` with a reason
- Every validation criterion is covered by at least one test
- Path is `docs/features/<issue-id>-slug.md` when an issue number is known, otherwise `docs/features/slug.md`

## Examples

See [examples.md](examples.md).
