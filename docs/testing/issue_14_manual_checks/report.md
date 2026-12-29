## Manual Verification for Issue #14

All steps passed.

**Verification PDF:** [issue-14.pdf](https://github.com/remitoudic/tomorrow_Factory/blob/fix/14-prepare-todo-reads-the-whole-board/docs/testing/issue_14_manual_checks/issue-14.pdf) (contains all steps and screenshots).

---

### 1. fetch_todo_items.py returns every ticket across paginated boards
- **Action:** Run fetch_todo_items.py --url <project URL> --all-statuses on a simulated 250-item board (3 pages) and on the live 15-item project board.
- **Expected:** The returned item count matches the board total (250 on 3 pages, 15 on live board) instead of stopping at 100.
- **Result:** Passed. Simulated 3-page board returned all 250 items (#1 to #250), and the live project board returned all 15 items.

![1. fetch_todo_items.py returns every ticket across paginated boards](docs/testing/issue_14_manual_checks/step1.png)
