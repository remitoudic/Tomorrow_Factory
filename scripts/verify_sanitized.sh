#!/usr/bin/env bash
# Scan repository text files for accidental secrets, PII, local home paths,
# live cloud resource links, or non-private hardcoded IPv4 addresses.
# Prints the file, line, and type of a finding, never its value: CI logs are public.
# Compatible with macOS bash 3.2.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

/usr/bin/python3 - "$REPO_ROOT" <<'PY'
import os
import re
import sys

repo_root = sys.argv[1]

SKIP_DIRS = {".git", "node_modules", "__pycache__", ".pytest_cache", ".worktrees"}
SKIP_SELF = os.path.join("scripts", "verify_sanitized.sh")

# The start of a key. It can follow an escaped line break such as \\n.
START = r"(?:(?<![A-Za-z0-9])|(?<=\\[nrt]))"
PATTERNS = [
    ("local-home-path", re.compile(r"/(?:Users|home)/[A-Za-z0-9._-]+")),
    ("private-key", re.compile(r"BEGIN [A-Z0-9 ]*PRIVATE KEY")),
    ("github-token", re.compile(START + r"(?:(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})")),
    ("aws-access-key", re.compile(START + r"AKIA[0-9A-Z]{16}\b")),
    # Without hyphens, or with a long part that has letters and digits. Ordinary hyphenated
    # words do not have such a part. Short random keys mix upper case, lower case, and digits.
    ("api-secret-sk", re.compile(
        START + r"sk-(?:[A-Za-z0-9]{20,}"
        r"|(?=[A-Za-z_-]*[0-9])(?=[a-z0-9_-]*[A-Z])(?=[A-Z0-9_-]*[a-z])[A-Za-z0-9_-]{20,}"
        r"|(?:[A-Za-z0-9_-]*-)?(?=[A-Za-z_]*[0-9])(?=[0-9_]*[A-Za-z])[A-Za-z0-9_]{16,})")),
    ("stripe-key", re.compile(START + r"[rs]k_(?:live|test)_[A-Za-z0-9]{16,}")),
    ("google-api-key", re.compile(START + r"AIza[A-Za-z0-9_-]{35}")),
    ("slack-token", re.compile(START + r"(?:xox[abcdeprs](?:\.xox[a-z])?|xapp)-(?=[A-Za-z-]*[0-9])[A-Za-z0-9-]{10,}")),
    ("slack-webhook", re.compile(r"hooks\.slack\.com/(?:services|workflows|triggers)/[A-Za-z0-9/_-]{20,}")),
    ("personal-email", re.compile(r"[A-Za-z0-9._%+-]+@(?:gmail\.com|yahoo\.[a-z.]+|outlook\.com|hotmail\.com|icloud\.com)\b", re.I)),
    ("eu-iban", re.compile(r"\b(?:DE|FR|NL|ES|IT|AT|CH|BE)[0-9]{2}[A-Z0-9]{11,26}\b")),
    ("google-resource-url", re.compile(r"https?://(?:docs\.google\.com/(?:spreadsheets|document)/d|drive\.google\.com/drive/folders)/[A-Za-z0-9_-]{15,}")),
]

IPV4_RE = re.compile(r"\b([0-9]{1,3}(?:\.[0-9]{1,3}){3})\b")


def is_allowed_ipv4(ip_str: str) -> bool:
    parts = ip_str.split(".")
    try:
        octets = [int(p) for p in parts]
    except ValueError:
        return True
    if any(o < 0 or o > 255 for o in octets):
        return True
    a, b, c, d = octets
    if a in (0, 10, 127):
        return True
    if a == 192 and b == 168:
        return True
    if a == 172 and 16 <= b <= 31:
        return True
    if a == 169 and b == 254:
        return True
    # RFC 5737 documentation/example ranges
    if (a, b, c) in ((192, 0, 2), (198, 51, 100), (203, 0, 113)):
        return True
    return False


def is_binary(data: bytes) -> bool:
    return b"\x00" in data


findings = []
scanned = 0

for root, dirs, files in os.walk(repo_root):
    dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
    for fname in sorted(files):
        full_path = os.path.join(root, fname)
        rel_path = os.path.relpath(full_path, repo_root)
        # In a git worktree, .git is a file that holds a local path.
        if rel_path in (SKIP_SELF, ".git"):
            continue
        try:
            with open(full_path, "rb") as fh:
                raw = fh.read()
        except OSError as exc:
            findings.append((rel_path, 0, "read-error", str(exc)))
            continue
        if is_binary(raw):
            continue
        scanned += 1
        text = raw.decode("utf-8", errors="replace")
        for lineno, line in enumerate(text.splitlines(), start=1):
            for label, rx in PATTERNS:
                if rx.search(line):
                    findings.append((rel_path, lineno, label, "[REDACTED]"))
            for m in IPV4_RE.finditer(line):
                ip = m.group(1)
                if not is_allowed_ipv4(ip):
                    findings.append((rel_path, lineno, "public-ipv4", "[REDACTED]"))

if findings:
    print(f"SANITIZATION FAILED: {len(findings)} finding(s) across {scanned} file(s):", file=sys.stderr)
    for rel_path, lineno, label, detail in findings:
        print(f"  - {rel_path}:{lineno} [{label}] {detail}", file=sys.stderr)
    sys.exit(1)

print(f"SANITIZATION OK ({scanned} files scanned)")
PY
