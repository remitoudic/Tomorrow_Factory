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
        "| Result | Notes |\n|---|---|\n| Passed | banner shown |",
        "| Result | Passed |",
        "## Ergebnis\n\nAlle Schritte bestanden.\n\n- **Ergebnis:** Bestanden.",
        "## Result\n![1](step1.png)\n- **Result:** Passed.",
        "| Endpoint | Status |\n|---|---|\n| /health | 200 |\n\n- **Result:** Passed.",
        "- **Expected result:** Failed login shows a banner.\n- **Result:** Passed.",
        "- **Test result:** 12 of 12\n- **Result:** Passed.",
        "- \u2705 **Result:** Passed",
        "**Overall result:** Passed",
        "| Step | Status |\n|:--|:-:|\n| Failed login | \u2705 |",
        "Ergebnis der Pr\u00fcfung: alles in Ordnung.\n**Ergebnis:** Bestanden.",
        "- Result list is sorted by date\n- **Result:** Passed.",
        "**Result:**\n\nPassed.",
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
        "| Step | Result |\n|---|---|\n| login | Passed |\n| pay | Failed: 500 error |",
        "| Step | Result |\n|---|---|\n| login | Passed |\n| pay | Failed with error 500 |",
        "| 1 | Login | Failed: no banner |\n| 2 | Logout | Passed |",
        "| 1 | Login | Failed (timeout) |\n| 2 | Logout | Passed |",
        "| 1 | Login | Not passed |\n| 2 | Logout | Passed |",
        "| 1 | Login | \u274c |\n| 2 | Logout | Passed |",
        "| Result | Failed |",
        "- **Result:** Passed.\n1. **Result:** Failed.",
        "- **Result:** Passed.\n#### Result: Failed",
        "- **Result:** Passed.\n**Step 2 result:** Failed",
        "- **Result:** Passed.\n**Result:**\n\nFailed.",
        "- **Result:** \u274c No banner",
        "- **Result:** Passed.\n**Step 2 result:** Crashed",
        "- **Result:** Passed.\n**Test result:** Error: 500",
        "- **Result:** Passed.\n**Testergebnis:** Abgebrochen",
        "- **Result:** Passed.\n**Overall result:** Failed",
        "- **Result:** Passed.\n**Test result:** Failed",
        "- **Result:** Passed.\n- \u274c **Result:** Failed",
        "- **Result:** Passed.\n**Result (mobile):** Failed",
        "- **Result:** Passed.\n**Gesamtergebnis:** Nicht bestanden",
        "- **Result:** Passed.\n## Result\nFailed",
        "- **Result:** Passed.\n| Login | Status |\n|---|---|\n| web | Failed: timeout |",
        "Not all steps passed.\n- **Result:** Passed.",
    ],
    "unclear": ["- **Result:** Skipped.", "- **Result:** Passed.\n- **Result:** The banner shows", "- **Ergebnis:** offen",
                "- **Result:** Passed.\n**Step 2 result:** Skipped",
                "| Step | Result |\n|---|---|\n| login | Passed |\n| pay | |"],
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
