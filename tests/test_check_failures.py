#!/usr/bin/env python3
"""Unit tests for skills/04-ship/issue-solving/scripts/check_failures.py."""

import importlib.util
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
SCRIPT_PATH = ROOT / "skills" / "04-ship" / "issue-solving" / "scripts" / "check_failures.py"

SPEC = importlib.util.spec_from_file_location("check_failures", SCRIPT_PATH)
assert SPEC and SPEC.loader
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


def write_results(tmp_dir, specs):
    path = Path(tmp_dir) / "results.json"
    payload = {
        "errors": [],
        "suites": [
            {
                "file": "tests/e2e/sample.spec.ts",
                "title": "Sample suite",
                "specs": specs,
                "suites": [],
            }
        ],
    }
    path.write_text(json.dumps(payload), encoding="utf-8")
    return path


def make_spec(title, status, file_name="tests/e2e/sample.spec.ts", expected="passed"):
    return {
        "file": file_name,
        "title": title,
        "tests": [
            {
                "projectName": "chromium",
                "expectedStatus": expected,
                "status": status,
                "results": [{"status": status}],
            }
        ],
    }


def run_check(results_path, known_text="", cmd_status=None):
    with tempfile.TemporaryDirectory() as kdir:
        known_file = Path(kdir) / "known_failures.txt"
        known_file.write_text(known_text, encoding="utf-8")
        argv = ["check_failures.py"]
        if cmd_status is not None:
            argv.extend(["--command-status", str(cmd_status)])
        argv.append(str(results_path))
        out = io.StringIO()
        with (
            mock.patch.object(MOD, "KNOWN_FILE", known_file),
            mock.patch.object(sys, "argv", argv),
            mock.patch.object(sys, "stdout", out),
        ):
            rc = MOD.main()
        return rc, out.getvalue()


class CheckFailuresTest(unittest.TestCase):
    def test_passing_and_flaky_results_exit_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(
                tmp,
                [
                    make_spec("loads page", "expected"),
                    make_spec("retries once", "flaky"),
                ],
            )
            rc, out = run_check(res, cmd_status=0)
        self.assertEqual(rc, 0)
        self.assertIn("passed: 1  flaky: 1", out)
        self.assertIn("NEW: 0", out)

    def test_known_failure_explains_exit_one(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(
                tmp,
                [
                    make_spec("passes", "expected"),
                    make_spec("known broken button", "unexpected"),
                ],
            )
            rc, out = run_check(
                res,
                known_text="sample.spec.ts :: known broken button\n",
                cmd_status=1,
            )
        self.assertEqual(rc, 0)
        self.assertIn("known: 1  NEW: 0", out)
        self.assertIn("KNOWN sample.spec.ts", out)

    def test_known_failure_does_not_explain_non_one_exit(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(tmp, [make_spec("known broken button", "unexpected")])
            rc, out = run_check(
                res,
                known_text="sample.spec.ts :: known broken button\n",
                cmd_status=2,
            )
        self.assertEqual(rc, 1)
        self.assertIn("exit code 2", out)

    def test_new_failure_exits_one(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(tmp, [make_spec("brand new regression", "unexpected")])
            rc, out = run_check(res, known_text="", cmd_status=1)
        self.assertEqual(rc, 1)
        self.assertIn("NEW: 1", out)
        self.assertIn("NEW   sample.spec.ts", out)

    def test_no_tests_ran_exits_two(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = Path(tmp) / "empty.json"
            res.write_text(json.dumps({"errors": [], "suites": []}), encoding="utf-8")
            rc, out = run_check(res, cmd_status=7)
        self.assertEqual(rc, 2)
        self.assertIn("NO TESTS RAN", out)
        self.assertIn("exit code was 7", out)

    def test_not_run_test_exits_one_despite_known_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(
                tmp,
                [make_spec("known broken button", "unexpected"), make_spec("later test", "skipped")],
            )
            rc, out = run_check(res, known_text="sample.spec.ts :: known broken button\n", cmd_status=1)
        self.assertEqual(rc, 1)
        self.assertIn("skipped: 0  not run: 1", out)
        self.assertIn("NOT RUN sample.spec.ts [chromium] Sample suite > later test", out)

    def test_only_not_run_tests_are_listed(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(tmp, [make_spec("later test", "skipped")])
            rc, out = run_check(res, cmd_status=0)
        self.assertEqual(rc, 2)
        self.assertIn("NOT RUN sample.spec.ts [chromium] Sample suite > later test", out)

    def test_intentional_skip_exits_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            res = write_results(
                tmp,
                [make_spec("passes", "expected"), make_spec("later", "skipped", expected="skipped")],
            )
            rc, out = run_check(res, cmd_status=0)
        self.assertEqual(rc, 0)
        self.assertIn("skipped: 1  not run: 0", out)


if __name__ == "__main__":
    unittest.main(verbosity=2)
