#!/usr/bin/env python3
"""Helpers for post_report.sh.

Subcommands:
  refs <report.md> <outDir>                  print referenced PNGs (ordered, unique); warn on stray PNGs
  existing <issue-num> <comments.json>       print "<id> <url> <login>" of latest report comment, exit 1 if none
  can-edit <login> <comment-id> <comments.json>  print yes/no: is that comment the user's latest one
  normalize <comment-body-file> <report.md> <max-desktop> <max-mobile>
                                             rewrite uploaded images to <img width=...>, exit 0 if changed
  verdict <report.md | ->                    print passed, failed, unclear, or missing for all steps
  width <png> <max-desktop> <max-mobile>     print the display width for one PNG
"""

import glob
import json
import os
import re
import struct
import sys

REF_RE = re.compile(
    r'!\[[^\]]*\]\(([^)]+\.png)\)|<img\b[^>]*\bsrc=["\']([^"\']+\.png)["\']',
    re.IGNORECASE,
)
ASSET_MD_RE = re.compile(r'!\[([^\]]*)\]\((https://github\.com/user-attachments/assets/[^)]+)\)')
# "- **Result:** Passed. ...", "Ergebnis: Nicht bestanden", or "| Result | Passed |".
RESULT_RE = re.compile(r"^[\s>*+|-]*(?:Result|Ergebnis)\b[\s:*_|]*(.*)$", re.IGNORECASE)
FAILED_RE = re.compile(r"^\W*(?:failed|fail|fails|not passed|did not pass|nicht bestanden|fehlgeschlagen)\b", re.IGNORECASE)
PASSED_RE = re.compile(r"^\W*(?:passed|pass|passes|bestanden)\b", re.IGNORECASE)
CELL_RE = re.compile(r"^\W*(?:(failed|fail|nicht bestanden|fehlgeschlagen)|(?:passed|pass|bestanden))\W*$", re.IGNORECASE)


def verdict(text):
    """Only the first words of a result count: a passed step can mention a failure."""
    found = set()
    for line in text.splitlines():
        result = RESULT_RE.match(line)
        if result and result.group(1).strip():
            words = result.group(1)
            found.add("failed" if FAILED_RE.match(words) else "passed" if PASSED_RE.match(words) else "unclear")
        elif line.lstrip().startswith("|"):
            for cell in map(CELL_RE.match, line.split("|")):
                if cell:
                    found.add("failed" if cell.group(1) else "passed")
        elif re.search(r"\bnot all steps passed\b", line, re.IGNORECASE):
            found.add("failed")
    return next((v for v in ("failed", "unclear", "passed") if v in found), "missing")


def png_size(path):
    with open(path, "rb") as f:
        header = f.read(24)
        if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n":
            raise ValueError(f"Not a valid PNG file: {path}")
        return struct.unpack(">II", header[16:24])


def calc_width(path, max_desktop, max_mobile):
    iw, ih = png_size(path)
    if ih > iw:
        return min(iw // 2, max_mobile) if iw > max_mobile else iw
    return min(iw // 2, max_desktop) if iw > max_desktop else iw


def cmd_refs(b_path, out_dir):
    with open(b_path, encoding="utf-8") as fh:
        text = fh.read()
    seen, missing = [], []
    for m in REF_RE.finditer(text):
        ref = (m.group(1) or m.group(2)).strip()
        if not os.path.isfile(ref):
            missing.append(ref)
        if ref not in seen:
            seen.append(ref)
    if missing:
        for r in missing:
            print(f"MISSING: {r}", file=sys.stderr)
        print("report references missing image(s) (paths are relative to the repo root)", file=sys.stderr)
        return 1
    if not seen:
        print("no screenshots referenced in report", file=sys.stderr)
        return 1
    norm = {os.path.normpath(r) for r in seen}
    for png in sorted(glob.glob(os.path.join(out_dir, "*.png"))):
        if os.path.basename(png).startswith("failure"):
            continue
        if os.path.normpath(png) not in norm:
            print(f"WARN: unreferenced screenshot {png} (not attached)", file=sys.stderr)
    for r in seen:
        print(r)
    return 0


def cmd_existing(num, comments_path, issue_id=None):
    with open(comments_path, encoding="utf-8") as fh:
        comments = json.load(fh) or []
    key = re.escape(str(issue_id or num))
    pat = re.compile(rf"(?:Manual Verification for Issue #{key}\b|issue_{key}_manual_checks)")
    matches = [c for c in comments if pat.search(c.get("body") or "")]
    if not matches:
        return 1
    c = matches[-1]
    print(f"{c['id']} {c['html_url']} {(c.get('user') or {}).get('login', '')}")
    return 0


def cmd_can_edit(login, comment_id, comments_path):
    with open(comments_path, encoding="utf-8") as fh:
        comments = json.load(fh) or []
    mine = [c for c in comments if (c.get("user") or {}).get("login") == login]
    print("yes" if mine and str(mine[-1]["id"]) == str(comment_id) else "no")
    return 0


def cmd_normalize(body_path, b_path, max_desktop, max_mobile):
    max_desktop, max_mobile = int(max_desktop), int(max_mobile)
    with open(body_path, encoding="utf-8") as fh:
        orig = fh.read()
    s = orig
    with open(b_path, encoding="utf-8") as fh:
        b_text = fh.read()

    html_refs = re.findall(r'<img\b[^>]*\bsrc=["\']([^"\']+\.png)["\'][^>]*>', b_text, re.IGNORECASE)
    for src in html_refs:
        stem = os.path.splitext(os.path.basename(src))[0]
        appended = [m for m in ASSET_MD_RE.finditer(s) if m.group(1) == stem]
        if not appended:
            continue
        last = appended[-1]
        url = last.group(2)
        s = s[: last.start()].rstrip("\n") + s[last.end():]
        width = calc_width(src, max_desktop, max_mobile)

        def repl(m, url=url, width=width):
            tag = re.sub(r'\bsrc=["\'][^"\']+["\']', f'src="{url}"', m.group(0), count=1)
            if not re.search(r'\bwidth\s*=', tag, re.IGNORECASE):
                tag = re.sub(r'^<img\b', f'<img width="{width}"', tag, count=1, flags=re.IGNORECASE)
            return tag

        s = re.sub(r'<img\b[^>]*\bsrc=["\']' + re.escape(src) + r'["\'][^>]*>', repl, s)

    md_refs = re.findall(r'!\[[^\]]*\]\(([^)]+\.png)\)', b_text, re.IGNORECASE)
    idx = [0]

    def rep_md(m):
        if idx[0] >= len(md_refs):
            return m.group(0)
        width = calc_width(md_refs[idx[0]], max_desktop, max_mobile)
        idx[0] += 1
        alt = m.group(1).replace('"', "&quot;")
        return f'<img width="{width}" alt="{alt}" src="{m.group(2)}" />'

    s = ASSET_MD_RE.sub(rep_md, s).rstrip() + "\n"
    if s == orig:
        return 1
    with open(body_path, "w", encoding="utf-8") as fh:
        fh.write(s)
    return 0


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd, args = argv[1], argv[2:]
    if cmd == "refs":
        return cmd_refs(*args)
    if cmd == "existing":
        return cmd_existing(*args)
    if cmd == "can-edit":
        return cmd_can_edit(*args)
    if cmd == "normalize":
        return cmd_normalize(*args)
    if cmd == "verdict":
        with open(0 if args[0] == "-" else args[0], encoding="utf-8") as fh:
            print(verdict(fh.read()))
        return 0
    if cmd == "width":
        print(calc_width(args[0], int(args[1]), int(args[2])))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
