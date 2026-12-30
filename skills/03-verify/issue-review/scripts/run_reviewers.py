#!/usr/bin/env python3
"""Run AI tools as reviewers and keep their results. Called by review.sh.

    run_reviewers.py list
    run_reviewers.py run <bundle folder> <reviews folder>
    run_reviewers.py add <reviews folder> <name> <model> <file>
    run_reviewers.py summary <reviews folder>
    run_reviewers.py headline <reviews folder>

Settings:
    FACTORY_REVIEWERS                names, separated by spaces. Without it, the first
                                     AUTO_COUNT tools that work are used.
    FACTORY_REVIEWER_<NAME>_CMD      command of a reviewer. It runs in the bundle folder, gets the
                                     prompt from the standard input, and prints its review.
    FACTORY_REVIEWER_<NAME>_MODEL    model of a reviewer. A review counts as independent only when
                                     its model is known and is not the one that wrote the code.
    FACTORY_REVIEW_AUTHOR            models that wrote the code, separated by commas (review.sh sets it)
    FACTORY_REVIEW_TIMEOUT_SECONDS   time limit of each reviewer
"""

import json
import os
import re
import shutil
import signal
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AUTO_COUNT = 2
# name: (program, command without write access, default model). Tools without a default model can
# run models of several companies, so the settings must name one.
KNOWN = {
    "claude": ("claude", 'claude -p --model "$REVIEW_MODEL" --tools Read,Grep,Glob --permission-mode dontAsk'
               " --safe-mode --strict-mcp-config --no-session-persistence", "sonnet"),
    "grok": ("grok", '{ cat prompt.md; echo; echo "You can only read files. You cannot run anything, so do not try."; }'
             ' > prompt-grok.md; grok --prompt-file prompt-grok.md -m "$REVIEW_MODEL" --tools read_file,grep,list_dir'
             " --disable-web-search --no-subagents --no-memory --permission-mode dontAsk", "grok-4.7"),
    "antigravity": ("agy", 'agy --mode plan --sandbox --model "$REVIEW_MODEL" -p "$(cat prompt.md)"', "gemini-4-neon-high"),
    "cursor": ("cursor-agent", "cursor-agent -p --mode ask --trust"
               ' ${REVIEW_MODEL:+--model "$REVIEW_MODEL"} "$(cat prompt.md)"', ""),
    "opencode": ("opencode", 'opencode run --agent plan ${REVIEW_MODEL:+--model "$REVIEW_MODEL"} "$(cat prompt.md)"', ""),
}
VERDICT_RE = re.compile(r"[*_`\s]*VERDICT:[*_`\s]*(approved?|changes needed)[*_`.\s]*", re.IGNORECASE)
COMPANIES = (
    ("anthropic", r"anthropic|claude|opus|sonnet|haiku|fable"), ("xai", r"\bx-?ai\b|grok"), ("google", r"google|gemini|gemma"),
    ("openai", r"openai|gpt|codex|\bo[0-9]"), ("deepseek", r"deepseek|\bjanus"), ("mistral", r"mistral|mixtral|pixtral|magistral|ministral|voxtral|mathstral|codestral|devstral"),
    ("meta", r"(?<!o)llama"), ("alibaba", r"qwen|qwq|qvq"), ("moonshot", r"kimi|moonshot"), ("zhipu", r"\bglm"), ("cursor", r"composer"),
    ("amazon", r"amazon|\bnova\b|\btitan\b"), ("cohere", r"cohere|\bcommand\b"), ("microsoft", r"microsoft|\bphi\b"),
    ("nvidia", r"nvidia|nemotron"), ("ibm", r"\bibm\b|granite"), ("minimax", r"minimax"),
)
# Only these words separate the models of one company. Names from different tools have many other
# words, such as a provider or the context size, and a wrong "same model" is the safe mistake.
LINES = {"opus", "sonnet", "haiku", "fable", "neon", "carbon", "hydrogen", "helium", "pro", "flash", "ultra", "gemma",
         "codex", "chat", "coder", "reasoner", "large", "small", "codestral", "devstral", "lite", "micro", "premier"}
# These companies also offer models of others, so nvidia/newlab-2 is not a model of Nvidia.
HOSTS = {"google", "amazon", "microsoft", "nvidia"}
SERVICES = HOSTS | {"openrouter", "router", "ollama", "bedrock", "vertex", "azure", "us", "eu", "apac", "global", "ai",
                    "github", "copilot", "opencode", "groq", "together", "togetherai", "fireworks", "huggingface", "hf",
                    "deepinfra", "cerebras", "replicate", "vercel", "gateway", "litellm", "lmstudio", "models"}
# Words that say nothing about who made a model.
SIZES = {"plus", "mini", "nano", "medium", "high", "xhigh", "low", "max", "fast", "turbo", "instruct", "thinking", "preview",
         "latest", "beta", "exp", "free", "batch", "tee", "nitro", "online", "floor", "extended", "it",
         "vl", "vision", "reasoning", "experimental", "fp", "code"}
# These names are other models than the main line of their company.
FAMILIES = {"mixtral", "pixtral", "magistral", "ministral", "voxtral", "mathstral", "codestral", "devstral", "qwq", "qvq", "janus"}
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


def own_words(text):
    """The words of a model name that can tell it from the other models."""
    return [w for w in re.findall(r"[a-z]{2,}", text.lower()) if w not in LINES | SIZES | SERVICES]


def company(model):
    """The company of a model, or the first word of its own when the company is not in the list."""
    parts, own = model.lower().split("/")[::-1], ""
    for part in parts:  # The name first, then what is before it: the maker or a service.
        key = next((key for key, pattern in COMPANIES if re.search(pattern, part)), "")
        if key and not (own and key in HOSTS):
            return key
        own = own or next(iter(own_words(part)), "")
    return own or (re.findall(r"[a-z]+", parts[0]) or [""])[0]


def same_model(one, other):
    """True for the same model line. Versions do not count: they share most of their weaknesses.

    Names from different tools differ a lot. In doubt this returns True, the safe mistake."""
    # The same name with other separators, for example with the company before it.
    full = [re.sub(r"[^a-z0-9]", "", m.lower()) for m in (one, other)]
    last = [re.sub(r"[^a-z0-9]", "", m.lower().rsplit("/", 1)[-1]) for m in (one, other)]
    if full[0] == full[1] or any(
            len(last[i]) > 4 and own_words((one, other)[i].rsplit("/", 1)[-1]) and last[i] in full[1 - i] for i in (0, 1)):
        return True
    names, listed = (one.lower(), other.lower()), {key for key, _ in COMPANIES}
    makers = [company(m) for m in names]
    known = [maker in listed for maker in makers]
    words = [set(re.findall(r"[a-z]+", m)) for m in names]
    if all(known):
        a, b = ((LINES | FAMILIES) & w for w in words)
        # A name such as "Mistral" alone can mean each of its models.
        exact = all(w & (LINES | FAMILIES | SIZES) or re.search(r"[0-9]", m) for w, m in zip(words, names))
        # A model built on another one names both: nvidia/llama-3.1-nemotron-70b-instruct.
        kin = [{maker} | {key for key, pattern in COMPANIES if re.search(pattern, name.rsplit("/", 1)[-1])}
               for maker, name in zip(makers, names)]
        if not kin[0] & kin[1] or (exact and a & FAMILIES != b & FAMILIES):
            return False
        return a <= b or b <= a
    if any(known):
        unknown = known.index(False)
        return bool(set(own_words(names[unknown].rsplit("/", 1)[-1]) or [makers[unknown]]) & words[1 - unknown])
    a, b = (set(own_words(m)) for m in names)
    return bool(a & b) if a and b else bool((words[0] & words[1]) - SERVICES)


def authors():
    names = [a.strip() for a in os.environ.get("FACTORY_REVIEW_AUTHOR", "").split(",") if re.search(r"[A-Za-z]", a)]
    return names or sys.exit("ERROR: the model that wrote the code is not known")


def independence(model):
    """How far a reviewer's model is from the author: "company", "model", "same", or "unknown"."""
    if not re.search(r"[A-Za-z]", model):
        return "unknown"
    if any(same_model(model, author) for author in authors()):
        return "same"
    return "model" if company(model) in map(company, authors()) else "company"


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


ACTIVE, LOCK = set(), threading.Lock()


def stop_group(process):
    try:
        os.killpg(process.pid, signal.SIGKILL)  # The reviewer and the programs it started.
    except (ProcessLookupError, PermissionError):  # It ended just now.
        pass


def stop(*_):
    """review.sh was stopped: end all reviewers, so that they cannot disturb the next round."""
    LOCK.acquire()  # Never released: no further reviewer can start.
    for process in ACTIVE:
        stop_group(process)
    os._exit(1)


def review(name, bundle, reviews, limit):
    """Run one reviewer and return its result."""
    found = command(name)
    if not found:
        return "failed: not installed, and no command is set"
    if independence(found[1]) == "same":
        return "failed: not started, because its model wrote the code"
    env = environment()
    env["REVIEW_MODEL"] = found[1]
    out, err = reviews / f"{name}.md", reviews / f"{name}.err"
    with open(bundle / "prompt.md") as stdin, open(out, "wb") as stdout, open(err, "wb") as stderr:
        with LOCK:
            process = subprocess.Popen(["bash", "-c", found[0]], cwd=bundle, env=env, stdin=stdin, stdout=stdout,
                                       stderr=stderr, start_new_session=True)
            ACTIVE.add(process)
        try:
            code = process.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            code = None
            stop_group(process)
            process.wait()
        with LOCK:
            ACTIVE.discard(process)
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
        # Other companies first: models of one company are trained in a similar way.
        distance = {n: independence(command(n)[1]) for n in KNOWN if command(n)}
        names, auto = [n for wanted in ("company", "model") for n in distance if distance[n] == wanted], True
    results = {}
    signal.signal(signal.SIGTERM, stop)
    while names:
        if os.getppid() != parent:
            sys.exit("ERROR: review.sh was stopped, so this round does not count")
        missing = AUTO_COUNT - sum(not r.startswith("failed") for r in results.values()) if auto else len(names)
        if missing <= 0:
            break
        batch, names = names[:missing], names[missing:]
        print(f"Waiting for {', '.join(batch)} (up to {limit} seconds) ...", flush=True)
        with ThreadPoolExecutor(len(batch)) as pool:
            results.update(zip(batch, pool.map(lambda n: review(n, bundle, reviews, limit), batch)))
    if os.getppid() != parent:
        sys.exit("ERROR: review.sh was stopped, so this round does not count")
    save(reviews, {name: [result, independence((command(name) or ("", ""))[1])] for name, result in results.items()})


def add(reviews, name, model, file):
    if not NAME_RE.fullmatch(name):
        sys.exit(f"ERROR: invalid reviewer name: '{name}' (use a-z, 0-9, and '-')")
    text = Path(file).read_text(errors="replace")
    result = verdict(text)
    if not result:
        sys.exit('ERROR: the last line of the review must be "VERDICT: approve" or "VERDICT: changes needed"')
    distance = independence(model)
    if distance in ("same", "unknown"):
        sys.exit(f"ERROR: this review does not count, because its model '{model}' " +
                 ("wrote the code" if distance == "same" else "is not known"))
    results = load(reviews)
    if not results.get(name, ["failed"])[0].startswith("failed"):
        sys.exit(f"ERROR: {name} already has a result in this round; use another name")
    (Path(reviews) / f"{name}.md").write_text(text)
    save(reviews, {**results, name: [result, distance]})


def counts(results):
    values = [result for result, _ in results.values()]
    return values.count("approve"), values.count("changes needed"), sum(v.startswith("failed") for v in values)


def independent(results):
    """The number of finished reviews by another model, and by a model of another company."""
    done = [distance for result, distance in results.values() if not result.startswith("failed")]
    return done.count("model") + done.count("company"), done.count("company")


def summary(reviews):
    results = load(reviews)
    for name, (result, _) in results.items():
        if not result.startswith("failed"):
            print(f"\n===== {name} =====\n{(Path(reviews) / f'{name}.md').read_text(errors='replace').strip()}")
    print()
    notes = {"company": "model of another company", "model": "other model of the same company", "same": "same model",
             "unknown": "model not known, does not count as independent"}
    for name, (result, distance) in results.items():
        print(f"REVIEWER {name}: {result}" + ("" if result.startswith("failed") else f" ({notes[distance]})"))
    approved, changes, _ = counts(results)
    if approved + changes and not independent(results)[0]:
        print("RESULT: no review by another model than the author's")
        return 3
    if changes:
        print("RESULT: changes needed")
        return 2
    print("RESULT: approved" if approved else "RESULT: no reviewer finished")
    return 0 if approved else 3


def headline(reviews):
    """The result for the pull request, without the names of the tools."""
    results = load(reviews)
    approved, changes, failed = counts(results)
    other, companies = independent(results)
    text = f"**Reviewers:** {approved} approved, {changes} asked for changes"
    print(text + (f", {failed} could not finish" if failed else ""))
    print(f"**Independence:** {other} of {approved + changes} reviews by another model than the one that wrote the code,"
          f" {companies} of them by a model of another company")


def show():
    names = chosen()
    print("Selected: " + (" ".join(names) if names else f"the first {AUTO_COUNT} that work"))
    for name in dict.fromkeys(list(KNOWN) + names):
        found = command(name)
        model = setting(name, "MODEL") or f"unknown, set FACTORY_REVIEWER_{name.upper().replace('-', '_')}_MODEL"
        print(f"  {name}: " + (f"available, model {found[1] or model}" if found else "not installed, and no command is set"))


def main(argv):
    actions = {"list": (show, 0), "run": (run, 2), "add": (add, 4), "summary": (summary, 1), "headline": (headline, 1)}
    if len(argv) < 2 or argv[1] not in actions or len(argv) - 2 != actions[argv[1]][1]:
        print(__doc__, file=sys.stderr)
        return 1
    return actions[argv[1]][0](*argv[2:]) or 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
