---
name: prepare-todo
description: "Use when the user invokes /prepare-todo, /prepare_todo, or asks to read tickets from a GitHub Project TODO column and prepare comprehensive feature specifications in docs/features/ on a branch. If no GitHub project URL is provided in the prompt, immediately ask the user for it."
metadata:
  category: workflow
  triggers:
    - "/prepare-todo"
    - "/prepare_todo"
    - "@prepare-todo"
    - "@prepare_todo"
    - prepare-todo
    - prepare_todo
    - github project todo
    - todo column
    - docs/features
---

# Prepare TODO Tickets Skill (`prepare-todo`)

Systematic workflow for reading all issues in the **TODO** column of a GitHub Project board and preparing comprehensive feature specification documents in `${FACTORY_SPEC_DIR:-docs/features}/` on a dedicated branch.

Each generated document follows the 4-section specification contract (`Problem`, `Solution proposed`, `Implementation plan`, `Testing strategy`) defined by `issue-description`, with GitHub-safe Mermaid diagrams, pass/fail validation criteria, and a multi-layer testing strategy.

---

## Workflow Overview

```mermaid
flowchart TD
    A["Trigger: /prepare-todo"] --> B{"URL provided in prompt?"}
    B -- No --> C["Ask user for GitHub Project URL"]
    C --> D["User provides Project URL"]
    B -- Yes --> E["Extract Project URL from message"]
    D --> E
    E --> F["Parse Owner and Project Number"]
    F --> G["Query Project Items via Helper Script / GraphQL"]
    G --> H["Filter Column: TODO / To-do / To do"]
    H --> I["For each ticket: Fetch details and comments"]
    I --> J["Create or checkout dedicated branch from default branch"]
    J --> K["Write specs in docs/features/<id>-<slug>.md"]
    K --> L["Commit feature specs on branch"]
    L --> M["Push branch and open Pull Request (no auto-close keywords)"]
    M --> N["Output final summary table"]
```

---

## Step 1: Acquire & Parse the GitHub Project URL (MANDATORY GATE)

### 1.1 Check Prompt for Existing Project URL
First, inspect the user's invocation message to check if a GitHub Project URL was already supplied:
- Examples:
  - `/prepare-todo https://github.com/users/example-org/projects/1`
  - `/prepare-todo https://github.com/orgs/example-org/projects/2`

If a URL matching `https://github.com/(users|orgs)/<owner>/projects/<number>` is present, extract it directly (ignoring surrounding text or punctuation) and proceed to **Step 1.3**.

### 1.2 Interactive Prompting (If URL is Missing)
**CRITICAL:** If the user invoked `/prepare-todo` without including a GitHub Project URL:
1. **DO NOT GUESS OR HARDCODE** a project URL.
2. **DO NOT EXECUTE** any scripts yet.
3. **IMMEDIATELY ASK the user** for the GitHub Project URL:
   > *"Please provide the GitHub Project URL to inspect (for example: `https://github.com/users/example-org/projects/1` or `https://github.com/orgs/example-org/projects/1`)."*
4. Pause and wait for the user's response before proceeding.

### 1.3 Extract Components from the Project URL
Once the URL is obtained:
1. **Owner Type:** `users` (User) vs `orgs` (Organization)
2. **Owner Login:** e.g. `example-org`
3. **Project Number:** e.g. `1`

---

## Step 2: Fetch Tickets in the TODO Column

Use the helper script located at `scripts/fetch_todo_items.py` inside this skill directory (or execute via `gh` CLI / GraphQL).

### Option A: Using the Helper Script (Recommended)

Run from this skill's directory (or pass the path to `scripts/fetch_todo_items.py`):
```bash
python3 scripts/fetch_todo_items.py --url "<PROJECT_URL>"
```
Or with explicit parameters:
```bash
python3 scripts/fetch_todo_items.py --owner "<OWNER>" --project <NUMBER> --owner-type <user|organization>
```

> **Note on Token Scopes:** If the command returns `missing required scopes [read:project]`, inform the user to run:
> ```bash
> gh auth refresh -s read:project
> ```

### Option B: Using GraphQL directly

If the script is not available, query the GraphQL endpoint directly:

```bash
gh api graphql -f query='
query($login: String!, $number: Int!) {
  user(login: $login) {
    projectV2(number: $number) {
      items(first: 100) {
        nodes {
          id
          fieldValues(first: 15) {
            nodes {
              ... on ProjectV2ItemFieldSingleSelectValue {
                name
                field { ... on ProjectV2SingleSelectField { name } }
              }
            }
          }
          content {
            ... on Issue {
              number
              title
              body
              url
              labels(first: 10) { nodes { name } }
            }
          }
        }
      }
    }
  }
}' -F login="<OWNER>" -F number=<NUMBER>
```
*(Replace `user` with `organization` if querying an organization project).*

### Column Matching Rules
Match the status field case-insensitively using:
- Exact: `TODO`, `To-do`, `To do`, `Todo`
- Fallback: If no column is named "TODO", inspect columns such as `Backlog`, `Open`, `Ready`, or `New`, and confirm with the user.

---

## Step 3: Fetch Deep Issue Details

For each ticket retrieved, if the body or discussion was truncated, retrieve full details:
```bash
gh issue view <ISSUE_NUMBER> --json number,title,body,labels,assignees,comments
```

---

## Step 4: Create a Dedicated Branch (Never Commit Specs Directly to `main`)

Specification preparation never commits directly to `${FACTORY_DEFAULT_BRANCH:-main}`.
Before writing any files to `${FACTORY_SPEC_DIR:-docs/features}/`:

1. Fetch latest default branch state and check working tree cleanliness:
   ```bash
   git fetch origin "${FACTORY_DEFAULT_BRANCH:-main}"
   git status
   ```
2. Create a dedicated documentation branch (or a per-issue worktree if preparing a single ticket for immediate implementation):
   ```bash
   git checkout -b "docs/prepare-todo-$(date +%Y%m%d)" "origin/${FACTORY_DEFAULT_BRANCH:-main}"
   ```

---

## Step 5: Write the Feature Specification Documents

For each ticket, create a markdown file in:
`${FACTORY_SPEC_DIR:-docs/features}/<issue-id>-<short-slug>.md`

*Slug convention:* Lowercase ASCII kebab-case, 2–6 words, under 60 characters (for example: `docs/features/235-session-recap-export.md`).

### Document Template (Aligned with `issue-description`)

Every specification must follow the 4-section contract:

```markdown
---
title: Short scannable outcome title
type: feature
---

## 1. Problem

- **What is wrong.** Current behavior and affected users/systems.
- **What changes.** The observable outcome this work introduces.
- **Causes.** Stated causes or `Inferred:` causes with evidence (`Unknown` if unclear).

## 2. Solution proposed

- **Description.** Observable behavior after the change, in sequence.
- **Validation criteria.**
  - [ ] Pass/fail check 1 (Given ... When ... Then ...)
  - [ ] Pass/fail check 2 (responsive UI, error handling, authorization)

## 3. Implementation plan

1. Backend / data model changes (schema, endpoints, validation, error handling).
2. Frontend / UI changes (routes, components, i18n, accessibility).
3. Observability / configuration updates.

*(Include **Open choices** here if any requirement is ambiguous; do not guess.)*

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Frontend as Frontend App
    participant Backend as Backend API
    participant DB as Database

    User->>Frontend: Trigger action
    Frontend->>Backend: POST /api/resource
    Backend->>DB: Persist or query state
    DB-->>Backend: Result
    Backend-->>Frontend: HTTP 200 OK
    Frontend-->>User: Updated UI state
```

## 4. Testing strategy

#### Manual testing
1. Action on screen -> visible pass -> visible fail.

#### Unit tests
- Planned file and per-test expectations.

#### Integration tests
- Multi-component checks (API + DB, worker + queue) or `Not applicable:` with reason.

#### End-to-end tests
- Planned spec file (`tests/e2e/issue_<issue-id>_<slug>.spec.ts`) covering happy path, error path, and desktop/mobile viewports (or `Not applicable:` with reason).
```

---

## Step 6: Commit on Branch, Open PR, and Report

1. Verify every created file in `${FACTORY_SPEC_DIR:-docs/features}/` follows the 4-section structure and redacts secrets/PII.
2. Stage and commit on the documentation branch:
   ```bash
   git add "${FACTORY_SPEC_DIR:-docs/features}/"
   git commit -m "docs(features): add specifications for TODO tickets (#<ID1>, #<ID2>)"
   ```
   > **CRITICAL RULE:** Never use auto-closing keywords (`Closes #`, `Fixes #`, `Resolves #`) in commit messages or PR bodies — use `Reference: Issue #<id>` instead. Never add AI/agent attribution trailers.

3. Push the branch and open a Pull Request:
   ```bash
   git push -u origin HEAD
   gh pr create --title "docs(features): prepare TODO ticket specifications" --body "Reference: Issue #<ID1>, Issue #<ID2>"
   ```

4. Present a clear summary table to the user:
   | Issue # | Title | File Path | Key Highlight |
   | :--- | :--- | :--- | :--- |
   | `#123` | Example Title | `docs/features/123-example-title.md` | Added export spec and E2E plan |

5. Ask the user which prepared ticket they would like to implement first (via `/issue-implementation` or `/issue-solving`).
