#!/usr/bin/env python3
"""Split Playwright failures into KNOWN (also fail on default branch) and NEW.

Run the suite with the JSON reporter, then:

    PLAYWRIGHT_JSON_OUTPUT_NAME=/tmp/x/results.json npx playwright test ... --reporter=line,json
    python3 check_failures.py [--command-status <exit code>] /tmp/x/results.json

Known entries come from ../references/known_failures.txt and support either:
    <spec-file>
    <spec-file> :: <test-title-substring>

Pass the test command's exit code with --command-status. A non-zero code is
accepted only when it is 1 (tests failed) and KNOWN failures explain it.

A test that should have run but did not (for example after a failed serial test or
setup project) is listed as NOT RUN. An intentional test.skip is not.

Exit 1 when a NEW failure, a top-level error, a NOT RUN test, or an unexplained
command failure exists, 2 when no tests ran, 0 otherwise.
"""

import json
import sys
from pathlib import Path

KNOWN_FILE = Path(__file__).resolve().parent.parent / "references" / "known_failures.txt"


def load_known_rules():
    """Return list of (file_pat, title_substr_or_None, raw_rule) tuples."""
    if not KNOWN_FILE.is_file():
        return []
    rules = []
    for raw_line in KNOWN_FILE.read_text(encoding="utf-8").splitlines():
        line = raw_line.split("#", 1)[0].strip()
        if not line:
            continue
        if "::" in line:
            file_part, title_part = line.split("::", 1)
            rules.append((file_part.strip(), title_part.strip() or None, line))
        else:
            rules.append((line, None, line))
    return rules


def walk(suite, seen_files, counts, failures, not_run, suite_file=None, describe_titles=()):
    cur_file = suite.get("file") or suite_file
    title = suite.get("title") or ""
    next_describes = describe_titles
    if title and suite.get("file") != title and (not cur_file or Path(cur_file).name != Path(title).name):
        next_describes = (*describe_titles, title)

    for spec in suite.get("specs", []):
        spec_file = spec.get("file") or cur_file or "?"
        rel_path = Path(spec_file).as_posix()
        base_name = Path(spec_file).name
        seen_files.add(rel_path)
        seen_files.add(base_name)

        spec_title = spec.get("title", "")
        full_title = " > ".join([*next_describes, spec_title]) if next_describes else spec_title

        for test in spec.get("tests", []):
            results = test.get("results", [])
            status = test.get("status")
            if status == "expected":
                counts["passed"] += 1
            elif status == "flaky":
                counts["flaky"] += 1
            elif status == "skipped":
                # Playwright also reports tests it never started as skipped. Only an
                # intentional skip is expected to be skipped.
                if test.get("expectedStatus") == "skipped":
                    counts["skipped"] += 1
                else:
                    not_run.append((base_name, test.get("projectName", ""), full_title))
            elif status == "unexpected" or (
                not status and results and results[-1].get("status") not in ("passed", "skipped")
            ):
                failures.append((rel_path, base_name, test.get("projectName", ""), full_title))
            else:
                counts["passed"] += 1

    for child in suite.get("suites", []):
        walk(child, seen_files, counts, failures, not_run, cur_file, next_describes)


def match_rule(rules, rel_path, base_name, full_title):
    for rule in rules:
        file_pat, title_pat, _ = rule
        if file_pat in (rel_path, base_name):
            if title_pat is None or title_pat.lower() in full_title.lower():
                return rule
    return None


def print_not_run(not_run):
    for name, project, title in not_run:
        print(f"  NOT RUN {name} [{project}] {title}")


def main():
    paths = sys.argv[1:]
    command_status = 0
    if paths[:1] == ["--command-status"] and len(paths) > 1:
        command_status = int(paths[1])
        paths = paths[2:]
    if not paths:
        print(__doc__)
        return 2

    seen_files = set()
    counts = {"passed": 0, "flaky": 0, "skipped": 0}
    test_failures = []
    not_run = []
    top_errors = []

    for path in paths:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for err in data.get("errors", []) or []:
            if isinstance(err, dict):
                msg = (err.get("message") or str(err)).splitlines()[0][:200]
                loc_file = (err.get("location") or {}).get("file") or "<CONFIG/LOAD ERROR>"
            else:
                msg = str(err).splitlines()[0][:200]
                loc_file = "<CONFIG/LOAD ERROR>"
            top_errors.append((Path(loc_file).name, "load-error", msg))
        for suite in data.get("suites", []):
            walk(suite, seen_files, counts, test_failures, not_run)

    total = counts["passed"] + counts["flaky"] + len(test_failures)
    if total == 0 and not top_errors:
        print("NO TESTS RAN: check spec filter or Playwright project selection.")
        print(f"The test command's exit code was {command_status}, with {len(not_run)} test(s) not started.")
        print_not_run(not_run)
        return 2

    rules = load_known_rules()
    matched_rules = set()
    broad_hits = []
    old = []
    new = list(top_errors)

    for rel_path, base_name, project, full_title in test_failures:
        rule = match_rule(rules, rel_path, base_name, full_title)
        if rule is not None:
            matched_rules.add(rule)
            old.append((base_name, project, full_title))
            if rule[1] is None:
                broad_hits.append((rule[0], full_title))
        else:
            new.append((base_name, project, full_title))

    total_failed = len(test_failures) + len(top_errors)
    print(
        f"total: {total}  passed: {counts['passed']}  flaky: {counts['flaky']}  "
        f"skipped: {counts['skipped']}  not run: {len(not_run)}  failed: {total_failed}  known: {len(old)}  NEW: {len(new)}"
    )
    for name, project, title in old:
        print(f"  KNOWN {name} [{project}] {title}")
    for name, project, title in new:
        print(f"  NEW   {name} [{project}] {title}")
    print_not_run(not_run)

    for file_pat, full_title in broad_hits:
        print(f"  WARN  broad whole-file rule matched: {file_pat} -> tighten to: {file_pat} :: {full_title}")

    for rule in rules:
        file_pat, _, raw_rule = rule
        if file_pat in seen_files and rule not in matched_rules:
            print(f"  STALE known_failures.txt entry passed: {raw_rule} (verify on default branch and remove)")

    if not_run:
        print(f"TESTS DID NOT RUN: {len(not_run)}. Fix the failure that stopped them; a known failure does not excuse them.")
    if new or not_run:
        return 1
    if command_status != 0 and not (command_status == 1 and old):
        print(f"E2E COMMAND FAILED with exit code {command_status}, and the results do not explain why.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
