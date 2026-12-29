#!/usr/bin/env python3
"""Unit and integration tests for skills/01-intake/prepare-todo/scripts/fetch_todo_items.py."""

import importlib.util
import io
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
SCRIPT_PATH = ROOT / "skills" / "01-intake" / "prepare-todo" / "scripts" / "fetch_todo_items.py"

SPEC = importlib.util.spec_from_file_location("fetch_todo_items", SCRIPT_PATH)
assert SPEC and SPEC.loader
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


def make_gql_page(numbers, has_next, end_cursor):
    nodes = []
    for num in numbers:
        nodes.append(
            {
                "id": f"PVTI_{num}",
                "fieldValues": {
                    "nodes": [
                        {
                            "name": "Todo" if num % 2 == 1 else "Done",
                            "field": {"name": "Status"},
                        }
                    ]
                },
                "content": {
                    "__typename": "Issue",
                    "number": num,
                    "title": f"Issue {num}",
                    "body": f"Body {num}",
                    "url": f"https://github.com/example/repo/issues/{num}",
                    "state": "OPEN",
                    "labels": {"nodes": [{"name": "bug"}]},
                },
            }
        )
    return json.dumps(
        {
            "data": {
                "user": {
                    "projectV2": {
                        "title": "Board",
                        "items": {
                            "pageInfo": {
                                "hasNextPage": has_next,
                                "endCursor": end_cursor,
                            },
                            "nodes": nodes,
                        },
                    }
                }
            }
        }
    )


class FetchTodoItemsUnitTest(unittest.TestCase):
    def test_three_pages_250_items(self):
        calls = []
        pages = [
            make_gql_page(range(1, 101), True, "cur1"),
            make_gql_page(range(101, 201), True, "cur2"),
            make_gql_page(range(201, 251), False, "cur3"),
        ]

        def fake_run(cmd):
            calls.append(cmd)
            idx = len(calls) - 1
            return subprocess.CompletedProcess(cmd, 0, stdout=pages[idx], stderr="")

        with mock.patch.object(MOD, "run_gh_command", side_effect=fake_run):
            items = MOD.fetch_items_via_graphql("octo", "user", 1)

        self.assertEqual(len(calls), 3)
        self.assertFalse(any(arg.startswith("after=") for arg in calls[0]))
        self.assertIn("after=cur1", calls[1])
        self.assertIn("after=cur2", calls[2])
        self.assertEqual(len(items), 250)
        todos = [it for it in items if MOD.is_todo_status(it["status"])]
        self.assertEqual(len(todos), 125)
        self.assertEqual(todos[-1]["number"], 249)

    def test_single_page_makes_one_request(self):
        calls = []
        page = make_gql_page([10, 11], False, "cur1")

        def fake_run(cmd):
            calls.append(cmd)
            return subprocess.CompletedProcess(cmd, 0, stdout=page, stderr="")

        with mock.patch.object(MOD, "run_gh_command", side_effect=fake_run):
            items = MOD.fetch_items_via_graphql("octo", "user", 1)

        self.assertEqual(len(calls), 1)
        self.assertEqual([it["number"] for it in items], [10, 11])

    def test_error_on_page_two_exits_nonzero(self):
        calls = []
        page1 = make_gql_page(range(1, 101), True, "cur1")

        def fake_run(cmd):
            calls.append(cmd)
            if len(calls) == 1:
                return subprocess.CompletedProcess(cmd, 0, stdout=page1, stderr="")
            return subprocess.CompletedProcess(cmd, 1, stdout="", stderr="API rate limit")

        stdout_buf = io.StringIO()
        stderr_buf = io.StringIO()
        with (
            mock.patch.object(MOD, "run_gh_command", side_effect=fake_run),
            mock.patch.object(sys, "argv", ["fetch_todo_items.py", "--owner", "octo", "--project", "1"]),
            mock.patch.object(sys, "stdout", stdout_buf),
            mock.patch.object(sys, "stderr", stderr_buf),
        ):
            with self.assertRaises(SystemExit) as ctx:
                MOD.main()

        self.assertNotEqual(ctx.exception.code, 0)
        self.assertEqual(stdout_buf.getvalue(), "")
        self.assertIn("page", stderr_buf.getvalue().lower())

    def test_cli_fallback_warns_when_limit_reached(self):
        payload = json.dumps(
            {"items": [{"id": f"i{i}", "status": "Todo", "title": f"T{i}"} for i in range(5)]}
        )

        def fake_run(cmd):
            self.assertIn("--limit", cmd)
            self.assertIn("5", cmd)
            return subprocess.CompletedProcess(cmd, 0, stdout=payload, stderr="")

        stderr_buf = io.StringIO()
        with (
            mock.patch.object(MOD, "run_gh_command", side_effect=fake_run),
            mock.patch.object(sys, "stderr", stderr_buf),
        ):
            items = MOD.fetch_items_via_cli("octo", 1, limit=5)

        self.assertIsNotNone(items)
        self.assertEqual(len(items), 5)
        self.assertIn("incomplete", stderr_buf.getvalue().lower())


class FetchTodoItemsIntegrationTest(unittest.TestCase):
    def test_subprocess_two_pages_and_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bin_dir = tmp_path / "bin"
            bin_dir.mkdir()
            page1 = tmp_path / "p1.json"
            page2 = tmp_path / "p2.json"
            page1.write_text(make_gql_page([1, 2], True, "c1"), encoding="utf-8")
            page2.write_text(make_gql_page([3, 4], False, "c2"), encoding="utf-8")

            gh_bin = bin_dir / "gh"
            gh_bin.write_text(
                f"""#!/usr/bin/env python3
import os, sys
args = " ".join(sys.argv[1:])
if "after=c1" in args:
    if os.environ.get("FAIL_PAGE2") == "1":
        sys.stderr.write("page 2 failed\\n")
        sys.exit(1)
    print(open({str(page2)!r}, encoding="utf-8").read())
else:
    print(open({str(page1)!r}, encoding="utf-8").read())
""",
                encoding="utf-8",
            )
            gh_bin.chmod(gh_bin.stat().st_mode | stat.S_IXUSR)

            env = os.environ.copy()
            env["PATH"] = f"{bin_dir}:{env['PATH']}"

            ok = subprocess.run(
                [sys.executable, str(SCRIPT_PATH), "--url", "https://github.com/users/octo/projects/1"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(ok.returncode, 0, ok.stderr)
            out_items = json.loads(ok.stdout)
            self.assertEqual([it["number"] for it in out_items], [1, 3])

            env["FAIL_PAGE2"] = "1"
            bad = subprocess.run(
                [sys.executable, str(SCRIPT_PATH), "--url", "https://github.com/users/octo/projects/1"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(bad.returncode, 0)
            self.assertEqual(bad.stdout.strip(), "")


if __name__ == "__main__":
    unittest.main(verbosity=2)
