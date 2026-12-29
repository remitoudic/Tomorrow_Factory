#!/usr/bin/env python3
"""Reserve one free port per name for a worktree and save them, or reuse the saved ones.

    allocate_ports.py <ports-file> <state-root> <first-port> <NAME> [<NAME> ...]

Writes NAME=port lines to <ports-file>. Skips ports that are in use and ports
saved for other worktrees. A file lock keeps parallel runs from choosing the
same port.
"""

import fcntl
import glob
import os
import socket
import sys


def read_ports(path):
    ports = {}
    try:
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                name, sep, value = line.strip().partition("=")
                if sep and value.isdigit():
                    ports[name] = int(value)
    except OSError:
        pass
    return ports


def is_free(port):
    for family, host in ((socket.AF_INET, "0.0.0.0"), (socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::"), (socket.AF_INET6, "::1")):
        try:
            sock = socket.socket(family, socket.SOCK_STREAM)
        except OSError:
            continue
        with sock:
            if family == socket.AF_INET6:
                sock.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
            try:
                sock.bind((host, port))
            except OSError as exc:
                if family == socket.AF_INET6 and exc.errno != 48 and exc.errno != 98:
                    continue  # IPv6 is not available on this machine
                return False
    return True


def main(argv):
    if len(argv) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    ports_file, state_root, first, names = argv[1], argv[2], int(argv[3]), argv[4:]
    os.makedirs(os.path.dirname(ports_file), exist_ok=True)
    with open(os.path.join(state_root, ".ports.lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        ports = read_ports(ports_file)
        taken = set(ports.values())
        for pattern in ("*/ports", "*/*/ports"):
            for path in glob.glob(os.path.join(state_root, pattern)):
                taken.update(read_ports(path).values())
        port = first
        for name in names:
            if name in ports:
                continue
            while port in taken or not is_free(port):
                port += 1
                if port > 65535:
                    print(f"no free port found from {first}", file=sys.stderr)
                    return 1
            ports[name] = port
            taken.add(port)
        with open(ports_file, "w", encoding="utf-8") as fh:
            fh.writelines(f"{name}={value}\n" for name, value in ports.items())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
