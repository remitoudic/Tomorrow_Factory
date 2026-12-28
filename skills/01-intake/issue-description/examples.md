# Examples

## Bug from a voice note

Input:

> so I was trying to deploy the agent and it just failed silently no error nothing the workflow ran but then poof gone from the list had to refresh and try again three times

Output file: `docs/features/14-agent-deploy-fails-silently.md` (`14` is the sample issue number)

```markdown
---
title: Agent deployment fails without an error
type: bug
---

## 1. Problem

### What is wrong
Deploying an agent finishes with no error, and the agent disappears from the list. A refresh and another attempt are required.

### What changes
A finished deploy leaves the agent in the list. A failure shows an error on that row.

### Causes
Unknown. The note says the workflow ran and the row was gone, and it does not say whether the record was deleted, hidden, or never saved.

## 2. Solution proposed

### Description
When the workflow finishes, the agent row stays visible. A failure shows its error without a manual refresh.

### Validation criteria
1. A failed deploy leaves the agent in the list and shows an error.
2. A successful deploy shows the agent without a manual refresh.

## 3. Implementation plan
The note says there is no error and the row is gone, so the fix is the visible status, not a guessed server cause.

1. When the workflow finishes in failure, write the error onto the agent row.
2. Leave that row in the list, including before a manual refresh.
3. Restore the row on the path that matches the cause. Depends on: What "disappears from the list" means.

### Open choices

#### What "disappears from the list" means
The note says the agent is "gone from the list" after the workflow finishes. A removed record, a filter hiding it, and a record that was never saved each need a different code change. The check "a failed deploy leaves the agent in the list" is the same outcome for all three.

- The record is deleted
- The record exists and the list hides it until refresh
- The record was never saved

## 4. Testing strategy

### Manual testing
1. Start a deploy and wait until the workflow finishes. Open the list without refreshing.
   Pass: a failure leaves the agent in the list and shows an error on that row. A success shows the agent.
   Fail: the row is missing, or a failure has no error, until you refresh.

### Unit tests
- Workflow result handler with a failed result: writes the error text onto the agent row and does not remove it.
- Workflow result handler with a successful result: marks the agent as deployed.

### Integration tests
- Deploy endpoint plus database, with the workflow forced to fail: the agent row still exists afterwards and carries the error.
- Agent list endpoint after a failed deploy: the agent is returned with its error.

### End-to-end tests
- `tests/e2e/issue_14_agent_deploy_fails_silently.spec.ts`: start a deploy that fails; the row stays in the list and shows the error without a reload.
- Same spec: a successful deploy shows the agent without a reload.
```

The cause is unknown, so the plan does not guess it. "Disappears" has more than one reading, so step 3 names that choice and does not pick it.

## Feature from a process note

Input:

> Contacts for the same company show up as separate customers. Search is noisy and new-customer stats are high. Keep the company as the main record, put people under it, and stop the order import from creating a new company when only the street changes. Do not merge old data in this change. Orders point at the address record, so editing one shared address would change every open order.

Output file: `docs/features/15-company-is-the-main-contact.md` (`15` is the sample issue number)

```markdown
---
title: Keep one company record per customer
type: feature
---

## 1. Problem

### What is wrong
The same company appears as several contacts. Search mixes the company with its people, and an existing customer can be counted as new.

### What changes
Staff find the company first. The import reuses a matching company, and a changed street becomes a child address. Contacts that already exist are not merged.

### Causes
The import creates a new company when the street changes. An order points at the address record, so editing one shared address would change every open order.

## 2. Solution proposed

### Description
1. Staff search and land on the company.
2. People and extra addresses are children of that company.
3. On import, a matching company is reused.
4. A new street creates a child address and leaves existing orders on their current address.

### Validation criteria
1. Searching a company name lists that company and hides its child contacts.
2. An order for an existing company with a new street adds a child address and does not create a company.
3. An open order keeps the address it was created with after a later order uses a different street.

## 3. Implementation plan
An order stores a reference to the address record. Changing that record would change every document that points at it.

```mermaid
flowchart TD
  import[Order import] --> match{Company matches?}
  match -->|yes| child[Add a child address when the street differs]
  match -->|open| fields[Match fields not chosen]
  child --> keep[Leave existing orders on their current address]
```

1. Make the default contact search list companies and open people from the company.
2. On import, attach the person and the order to the matching company instead of creating a second company.
3. When the street differs, add a child address and leave existing orders on the address they already reference.
4. Choose the company match fields. Depends on: What counts as the same company.

### Open choices

#### What counts as the same company
The note says the import must reuse a matching company and does not name the fields. VAT ID, company name plus postal code, and email each treat a different set of orders as duplicates. Validation criterion 2 cannot pass or fail until one reading is chosen.

- Match on VAT ID
- Match on company name plus postal code
- Match on email

## 4. Testing strategy

### Manual testing
1. Search a known company name.
   Pass: the company is listed and its child contacts are hidden.
   Fail: the people appear as separate customers.
2. Import an order for that company with a new street.
   Pass: a child address is added and no second company is created.
   Fail: a new company appears.
3. Open an existing order after that import.
   Pass: it still shows the address it was created with.
   Fail: that order now shows the new street.

### Unit tests
- Company search with a company name: returns the company and no child contacts.
- Import mapping with a matching company and a new street: returns "add child address", not "create company". Depends on: What counts as the same company.

### Integration tests
- Order import plus database: importing an order for an existing company with a new street creates one child address and no company.
- After that import, the earlier order still references its original address record.

### End-to-end tests
- `tests/e2e/issue_15_company_is_the_main_contact.spec.ts`: search a company name; the company is listed and its people are not.
- Same spec: open an existing order after an import with a new street; it still shows its original address.
```
