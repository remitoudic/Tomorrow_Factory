#!/usr/bin/env python3
"""Run AI tools as reviewers and keep their results. Called by review.sh.

    run_reviewers.py list
    run_reviewers.py run <bundle folder> <reviews folder>
    run_reviewers.py add <reviews folder> <name> <file>
    run_reviewers.py summary <reviews folder>
    run_reviewers.py headline <reviews folder>

Settings:
    FACTORY_REVIEWERS                names, separated by spaces. Without it, the first
                                     AUTO_COUNT tools that work are used.
    FACTORY_REVIEWER_<NAME>_CMD      command of a reviewer. It runs in the bundle folder, gets the
                                     prompt from the standard input, and prints its review.
    FACTORY_REVIEWER_<NAME>_MODEL    model for a known tool
    FACTORY_REVIEW_TIMEOUT_SECONDS   time limit of each reviewer
"""

import json
import os
import re
import shutil
import signal
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AUTO_COUNT = 2
# name: (program, command without write access, default model). "" is the default of the tool.
KNOWN = {
    "claude": ("claude", 'claude -p --model "$REVIEW_MODEL" --tools Read,Grep,Glob --permission-mode dontAsk'
               " --safe-mode --strict-mcp-config --no-session-persistence", "sonnet"),
    "grok": ("grok", 'grok --prompt-file prompt.md -m "$REVIEW_MODEL" --tools read_file,grep,list_dir'
             " --disable-web-search --no-subagents --no-memory --permission-mode dontAsk", "grok-4.7"),
    "antigravity": ("agy", 'agy --mode plan --sandbox ${REVIEW_MODEL:+--model "$REVIEW_MODEL"} -p "$(cat prompt.md)"', ""),
    "cursor": ("cursor-agent", "cursor-agent -p --mode ask --trust"
               ' ${REVIEW_MODEL:+--model "$REVIEW_MODEL"} "$(cat prompt.md)"', ""),
    "opencode": ("opencode", 'opencode run --agent plan ${REVIEW_MODEL:+--model "$REVIEW_MODEL"} "$(cat prompt.md)"', ""),
}
VERDICT_RE = re.compile(r"[*_`\s]*VERDICT:[*_`\s]*(approved?|changes needed)[*_`.\s]*", re.IGNORECASE)
NAME_RE = re.compile(r"[a-z0-9][a-z0-9-]*")


def setting(name, kind):
    return os.environ.get(f"FACTORY_REVIEWER_{name.upper().replace('-', '_')}_{kind}", "")


def environment():
    env = dict(os.environ)
    home = os.path.expanduser("~")
    # Remote and scheduled shells often do not have the folders where these tools are installed.
    env["PATH"] = os.pathsep.join([env.get("PATH", ""), f"{home}/.local/bin", f"{home}/.opencode/bin"])
    env.pop("CLAUDECODE", None)  # Claude Code does not start inside itself.
    return env


def command(name):
    """The command and model of a reviewer, or None when it is not available."""
    custom = setting(name, "CMD")
    if custom:
        return custom, setting(name, "MODEL")
    if name not in KNOWN:
        return None
    program, cmd, model = KNOWN[name]
    if not shutil.which(program, path=environment()["PATH"]):
        return None
    return cmd, setting(name, "MODEL") or model


def chosen():
    return os.environ.get("FACTORY_REVIEWERS", "").replace(",", " ").split()


def verdict(text):
    """Only the last line counts: a review can quote the verdict lines of the prompt."""
    lines = text.strip().splitlines()
    match = VERDICT_RE.fullmatch(lines[-1]) if lines else None
    if not match:
        return ""
    return "changes needed" if match.group(1).lower() == "changes needed" else "approve"


def time_limit():
    value = os.environ.get("FACTORY_REVIEW_TIMEOUT_SECONDS") or "900"
    if not value.isdigit() or int(value) == 0:
        sys.exit(f"ERROR: FACTORY_REVIEW_TIMEOUT_SECONDS must be a number of seconds, not '{value}'")
    return int(value)


def review(name, bundle, reviews, limit):
    """Run one reviewer and return its result."""
    found = command(name)
    if not found:
        return "failed: not installed, and no command is set"
    env = environment()
    env["REVIEW_MODEL"] = found[1]
    out, err = reviews / f"{name}.md", reviews / f"{name}.err"
    with open(bundle / "prompt.md") as stdin, open(out, "wb") as stdout, open(err, "wb") as stderr:
        process = subprocess.Popen(["bash", "-c", found[0]], cwd=bundle, env=env, stdin=stdin, stdout=stdout,
                                   stderr=stderr, start_new_session=True)
        try:
            code = process.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            code = None
            try:
                os.killpg(process.pid, signal.SIGKILL)  # The reviewer and the programs it started.
            except (ProcessLookupError, PermissionError):  # It ended just now.
                pass
            process.wait()
    result = verdict(out.read_text(errors="replace"))
    if code is None:
        result = f"failed: no answer within {limit} seconds"
    elif code != 0:
        lines = err.read_text(errors="replace").strip().splitlines()
        result = f"failed: exit code {code}" + (f", {lines[-1][:200]}" if lines else "")
    elif not result:
        result = "failed: no verdict in its answer"
    if result.startswith("failed"):
        out.rename(out.with_suffix(".failed"))
    return result


def load(reviews):
    path = Path(reviews) / "results.json"
    return json.loads(path.read_text()) if path.is_file() else {}


def save(reviews, results):
    (Path(reviews) / "results.json").write_text(json.dumps(results, indent=1))


def run(bundle, reviews):
    bundle, reviews, limit, parent = Path(bundle), Path(reviews), time_limit(), os.getppid()
    names, auto = list(dict.fromkeys(chosen())), False
    for name in names:
        if not NAME_RE.fullmatch(name):
            sys.exit(f"ERROR: invalid reviewer name in FACTORY_REVIEWERS: '{name}' (use a-z, 0-9, and '-')")
    if not names:
        names, auto = [n for n in KNOWN if command(n)], True
    results = {}
    while names:
        missing = AUTO_COUNT - sum(not r.startswith("failed") for r in results.values()) if auto else len(names)
        if missing <= 0:
            break
        batch, names = names[:missing], names[missing:]
        print(f"Waiting for {', '.join(batch)} (up to {limit} seconds) ...", flush=True)
        with ThreadPoolExecutor(len(batch)) as pool:
            results.update(zip(batch, pool.map(lambda n: review(n, bundle, reviews, limit), batch)))
    if os.getppid() != parent:
        sys.exit("ERROR: review.sh was stopped, so this round does not count")
    save(reviews, results)


def add(reviews, name, file):
    if not NAME_RE.fullmatch(name):
        sys.exit(f"ERROR: invalid reviewer name: '{name}' (use a-z, 0-9, and '-')")
    text = Path(file).read_text(errors="replace")
    result = verdict(text)
    if not result:
        sys.exit('ERROR: the last line of the review must be "VERDICT: approve" or "VERDICT: changes needed"')
    results = load(reviews)
    if not results.get(name, "failed").startswith("failed"):
        sys.exit(f"ERROR: {name} already has a result in this round; use another name")
    (Path(reviews) / f"{name}.md").write_text(text)
    save(reviews, {**results, name: result})


def counts(results):
    values = list(results.values())
    return values.count("approve"), values.count("changes needed"), sum(v.startswith("failed") for v in values)


def summary(reviews):
    results = load(reviews)
    for name, result in results.items():
        if not result.startswith("failed"):
            print(f"\n===== {name} =====\n{(Path(reviews) / f'{name}.md').read_text(errors='replace').strip()}")
    print()
    for name, result in results.items():
        print(f"REVIEWER {name}: {result}")
    approved, changes, _ = counts(results)
    if changes:
        print("RESULT: changes needed")
        return 2
    print("RESULT: approved" if approved else "RESULT: no reviewer finished")
    return 0 if approved else 3


def headline(reviews):
    """The result for the pull request, without the names of the tools."""
    approved, changes, failed = counts(load(reviews))
    text = f"**Reviewers:** {approved} approved, {changes} asked for changes"
    print(text + (f", {failed} could not finish" if failed else ""))


def show():
    names = chosen()
    print("Selected: " + (" ".join(names) if names else f"the first {AUTO_COUNT} that work"))
    for name in dict.fromkeys(list(KNOWN) + names):
        print(f"  {name}: " + ("available" if command(name) else "not installed, and no command is set"))


def main(argv):
    actions = {"list": (show, 0), "run": (run, 2), "add": (add, 3), "summary": (summary, 1), "headline": (headline, 1)}
    if len(argv) < 2 or argv[1] not in actions or len(argv) - 2 != actions[argv[1]][1]:
        print(__doc__, file=sys.stderr)
        return 1
    return actions[argv[1]][0](*argv[2:]) or 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
