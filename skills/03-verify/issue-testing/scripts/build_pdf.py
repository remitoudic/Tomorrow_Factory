#!/usr/bin/env python3
"""Build a one-screenshot-per-page PDF. Reads a JSON object from stdin.

{"pdfPath": "...", "pages": [{"image": "...", "title": "...", "note": "Passed. ..."}]}

Optional flags:
  --write-report <path>    Generate report.md from the same pages JSON.
  --branch <branch>        Override current git branch for the PDF link.
  --repo <owner/repo>      Override GitHub owner/repo parsed from git origin.
  --default-branch <name>  Default branch name to refuse (default: main).

A note starting with "Passed" is green, "Failed" red, and others neutral gray.
"""

import argparse
import json
import os
import re
import subprocess
import sys

TITLE_FONT, TITLE_SIZE, TITLE_LEAD = "Helvetica-Bold", 13, 16
NOTE_FONT, NOTE_SIZE, NOTE_LEAD = "Helvetica", 10, 12.5


def load_pdf_deps():
    try:
        from PIL import Image
        from reportlab.lib.pagesizes import A4
        from reportlab.lib.units import mm
        from reportlab.lib.utils import ImageReader, simpleSplit
        from reportlab.pdfgen import canvas
    except ImportError as exc:
        sys.stderr.write(
            f"Missing dependency for PDF generation ({exc}). "
            "Install with: pip install pillow reportlab\n"
        )
        sys.exit(1)
    return Image, A4, mm, ImageReader, simpleSplit, canvas


def note_color(note):
    low = note.lower()
    if low.startswith("failed") or low.startswith("fail"):
        return (0.72, 0.11, 0.11)
    if low.startswith("passed") or low.startswith("pass"):
        return (0.09, 0.45, 0.22)
    return (0.15, 0.15, 0.15)


def parse_args():
    parser = argparse.ArgumentParser(
        description="Build manual-check PDF (and optional report.md)."
    )
    parser.add_argument(
        "--write-report",
        dest="write_report",
        default=None,
        help="Path to write report.md",
    )
    parser.add_argument(
        "--branch",
        default=None,
        help="Override git branch name for PDF blob link",
    )
    parser.add_argument(
        "--repo",
        default=None,
        help="Override GitHub owner/repo",
    )
    parser.add_argument(
        "--default-branch",
        default=os.environ.get("FACTORY_DEFAULT_BRANCH", "main"),
        help="Default branch name to refuse when writing report.md",
    )
    return parser.parse_args()


def git_out(cwd, *args):
    return subprocess.check_output(
        ["git", "-C", cwd, *args], text=True, stderr=subprocess.PIPE
    ).strip()


def parse_github_repo(remote_url):
    m = re.search(r"github\.com[:/]([^/]+/[^/.]+?)(?:\.git)?/?$", remote_url.strip())
    if not m:
        raise ValueError(f"Could not parse GitHub owner/repo from remote URL: {remote_url}")
    return m.group(1)


def write_report(report_path, data, branch_override, repo_override, default_branch):
    pdf_abs = os.path.realpath(data["pdfPath"])
    start_dir = os.path.dirname(pdf_abs)
    if not os.path.isdir(start_dir):
        start_dir = os.path.dirname(os.path.realpath(report_path))

    repo_root = os.path.realpath(git_out(start_dir, "rev-parse", "--show-toplevel"))
    branch = branch_override or git_out(repo_root, "branch", "--show-current")
    if not branch or branch == default_branch:
        raise ValueError(
            f"Refusing to write report.md: invalid branch '{branch or 'DETACHED'}' "
            f"(must be a feature branch, not '{default_branch}')"
        )

    owner_repo = repo_override or parse_github_repo(
        git_out(repo_root, "remote", "get-url", "origin")
    )

    issue = str(data.get("issue") or "").strip()
    if not issue:
        m = re.search(r"issue-([0-9]+[a-z0-9_-]*)", os.path.basename(pdf_abs), re.IGNORECASE)
        issue = m.group(1) if m else ""
    if not issue:
        raise ValueError("Could not determine issue key from pages JSON or pdfPath")

    rel_pdf = os.path.relpath(pdf_abs, repo_root).replace(os.sep, "/")
    pdf_name = os.path.basename(pdf_abs)
    pages = data["pages"]
    all_passed = bool(pages) and all(
        ((p.get("note") or "").strip().lower().startswith("passed"))
        for p in pages
    )
    summary = "All steps passed." if all_passed else "Not all steps passed."

    lines = [
        f"## Manual Verification for Issue #{issue}",
        "",
        summary,
        "",
        f"**Verification PDF:** [{pdf_name}](https://github.com/{owner_repo}/blob/{branch}/{rel_pdf}) (contains all steps and screenshots).",
        "",
        "---",
    ]
    for p in pages:
        title = (p.get("title") or "").strip()
        action = (p.get("action") or "").strip()
        expect = (p.get("expect") or "").strip()
        note = (p.get("note") or "").strip() or "Pending."
        img_abs = os.path.realpath(p["image"])
        rel_img = os.path.relpath(img_abs, repo_root).replace(os.sep, "/")

        lines.extend(["", f"### {title}"])
        if action:
            lines.append(f"- **Action:** {action}")
        if expect:
            lines.append(f"- **Expected:** {expect}")
        lines.append(f"- **Result:** {note}")
        lines.extend(["", f"![{title}]({rel_img})"])

    os.makedirs(os.path.dirname(os.path.abspath(report_path)), exist_ok=True)
    with open(report_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines).rstrip() + "\n")
    print(f"REPORT {report_path}")


def main():
    args = parse_args()
    Image, A4, mm, ImageReader, simpleSplit, canvas = load_pdf_deps()
    data = json.load(sys.stdin)
    pages = data["pages"]
    os.makedirs(os.path.dirname(os.path.abspath(data["pdfPath"])), exist_ok=True)
    pdf = canvas.Canvas(data["pdfPath"], pagesize=A4)
    width, height = A4
    left = 18 * mm
    max_w = width - 36 * mm
    total = len(pages)

    for idx, page in enumerate(pages, start=1):
        y = height - 16 * mm
        pdf.setFillColorRGB(0.06, 0.16, 0.32)
        pdf.setFont(TITLE_FONT, TITLE_SIZE)
        for line in simpleSplit(page.get("title", ""), TITLE_FONT, TITLE_SIZE, max_w):
            pdf.drawString(left, y, line)
            y -= TITLE_LEAD

        note = (page.get("note") or "").strip()
        if note:
            y -= 2
            pdf.setFillColorRGB(*note_color(note))
            pdf.setFont(NOTE_FONT, NOTE_SIZE)
            for line in simpleSplit(note, NOTE_FONT, NOTE_SIZE, max_w):
                pdf.drawString(left, y, line)
                y -= NOTE_LEAD

        img_top = y - 4 * mm
        bottom = 16 * mm
        iw, ih = Image.open(page["image"]).size
        scale = min(max_w / iw, (img_top - bottom) / ih)
        pdf.drawImage(
            ImageReader(page["image"]),
            left,
            img_top - ih * scale,
            width=iw * scale,
            height=ih * scale,
            preserveAspectRatio=True,
            mask="auto",
        )

        pdf.setFillColorRGB(0.5, 0.5, 0.5)
        pdf.setFont("Helvetica", 8)
        pdf.drawRightString(width - left, 10 * mm, f"Page {idx} / {total}")
        pdf.showPage()

    pdf.save()
    print(data["pdfPath"])

    if args.write_report:
        try:
            write_report(
                args.write_report,
                data,
                args.branch,
                args.repo,
                args.default_branch,
            )
        except Exception as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            sys.exit(1)


if __name__ == "__main__":
    main()
