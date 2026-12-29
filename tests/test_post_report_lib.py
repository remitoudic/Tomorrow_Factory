#!/usr/bin/env python3
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(ROOT, "skills/04-ship/issue-solving/scripts"))
from post_report_lib import verdict  # noqa: E402

CASES = {
    "passed": [
        "- **Result:** Passed.",
        "**Result:** Passed. The failed-login banner shows",
        "**Ergebnis:** Bestanden. Der fehlgeschlagene Login wird angezeigt.",
        "Result: passed",
        "- **Result**: \u2705 Passed",
        "| Step | Result |\n|---|---|\n| Failed login shows a banner | Passed |",
        "All steps passed.\n- **Result:** Passed.",
        "The results: failed logins are listed.\n- **Result:** Passed.",
    ],
    "failed": [
        "**Result:** Failed.",
        "**Ergebnis:** Nicht bestanden.",
        "ERGEBNIS: nicht bestanden",
        "- **Result:** Not passed",
        "- **Ergebnis:** Fehlgeschlagen: kein Banner",
        "- **Result:** Passed.\n- **Result:** Failed.",
        "| 1 | Login | Failed |",
        "| 1 | Login | **Nicht bestanden.** |",
        "Not all steps passed.\n- **Result:** Passed.",
    ],
    "unclear": ["- **Result:** Skipped.", "- **Result:** Passed.\n- **Result:** The banner shows", "- **Ergebnis:** offen"],
    "missing": ["", "All steps passed.", "- **Result:**", "The failed-login banner shows"],
}


class Verdict(unittest.TestCase):
    def test_cases(self):
        for expected, texts in CASES.items():
            for text in texts:
                with self.subTest(text=text):
                    self.assertEqual(verdict(text), expected)


if __name__ == "__main__":
    unittest.main()
