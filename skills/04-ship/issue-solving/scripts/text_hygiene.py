#!/usr/bin/env python3
"""Check a commit message or pull request text from the standard input.

    text_hygiene.py <name of the text>

Prints a FAIL line for each AI attribution or auto-closing keyword and exits 1.
"""

import re
import sys

TOOLS = r"(?:Cursor|cursoragent|Claude|Gemini|Antigravity|Copilot|Anthropic|OpenAI|ChatGPT|Codex)"
MARKUP = r"[\s\[*_`]*"  # The tool name can be a Markdown link, bold, or code.
CHECKS = (
    ("AI attribution", re.compile(
        rf"(?im)^\s*(?:Co-authored-by|Signed-off-by)\s*:.*\b{TOOLS}\b"
        rf"|(?<![A-Za-z0-9])(?:Generated\s+(?:by|with)|Made\s+with)\b{MARKUP}(?:{TOOLS}|AI)(?![A-Za-z0-9])")),
    ("auto-closing keyword", re.compile(r"(?i)\b(?:Closes?|Closed|Fix(?:es|ed)?|Resolves?|Resolved)\s+#[0-9]+")),
)


def main(argv):
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    text = sys.stdin.buffer.read().decode("utf-8", errors="replace")
    bad = 0
    for kind, pattern in CHECKS:
        for match in pattern.finditer(text):
            print(f"FAIL: {argv[1]} contains {kind}: {match.group(0).strip()}", file=sys.stderr)
            bad = 1
    return bad


if __name__ == "__main__":
    sys.exit(main(sys.argv))
