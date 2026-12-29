#!/usr/bin/env python3
"""Find settings that make a Compose stack share resources with another stack.

    check_compose.py <stack command>...

Run it in the worktree with COMPOSE_PROJECT_NAME set. It looks for `docker compose`
in each command and reads that Compose configuration. Fixed container, volume, and
network names, and a fixed project name, are printed one per line, and the exit code
is 1. Commands that do not call Compose directly (such as `make up`) are not checked.
"""

import json
import os
import shlex
import subprocess
import sys

FLAGS_WITH_VALUE = {
    "-f", "--file", "-p", "--project-name", "--profile", "--env-file",
    "--project-directory", "--ansi", "--progress", "--parallel",
}


def compose_calls(command):
    """Yield (program, global flags) for each Compose call in a shell command."""
    lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
    lexer.whitespace_split = True
    try:
        words = [os.path.expandvars(word) for word in lexer]
    except ValueError:
        return
    for i, word in enumerate(words):
        if os.path.basename(word) == "docker-compose":
            program, rest = [word], words[i + 1:]
        elif os.path.basename(word) == "docker" and words[i + 1:i + 2] == ["compose"]:
            program, rest = [word, "compose"], words[i + 2:]
        else:
            continue
        flags = []
        while rest and rest[0].startswith("-"):
            count = 2 if rest[0] in FLAGS_WITH_VALUE else 1
            flags += rest[:count]
            rest = rest[count:]
        yield program, flags


def problems(config, project):
    if config.get("name") != project:
        yield f"project name '{config.get('name')}' (remove -p or --project-name)"
    for name, service in (config.get("services") or {}).items():
        if project not in (service.get("container_name") or project):
            yield f"container_name '{service['container_name']}' of service '{name}'"
    for kind in ("volumes", "networks"):
        for key, item in (config.get(kind) or {}).items():
            item = item or {}
            # `down` never removes external volumes and networks.
            if not item.get("external") and project not in (item.get("name") or project):
                yield f"name '{item['name']}' of {kind[:-1]} '{key}'"


def main():
    project = os.environ["COMPOSE_PROJECT_NAME"]
    found = []
    for command in sys.argv[1:]:
        for program, flags in compose_calls(command):
            try:
                result = subprocess.run(
                    [*program, *flags, "config", "--format", "json"],
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True, timeout=60,
                )
                config = json.loads(result.stdout)
            except (OSError, ValueError, subprocess.TimeoutExpired):
                print("WARN: could not read the Compose configuration, so fixed names were not checked", file=sys.stderr)
                continue
            found += [p for p in problems(config, project) if p not in found]
    print("\n".join(found))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
