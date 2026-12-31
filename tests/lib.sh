# shellcheck shell=bash
# Shared helpers for the shell tests. Source, do not run.
# Everything happens in a temporary folder with its own HOME and a fake `gh`.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC2034
SK="$ROOT/skills/04-ship/issue-solving/scripts"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
for v in $(env | sed -n 's/^\(FACTORY_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done

export HOME="$TMP/home" XDG_CACHE_HOME="$TMP/cache" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
mkdir -p "$HOME" "$TMP/bin"
# Default fake gh: answers every call with $FAKE_GH_OUT.
printf '#!/bin/bash\nprintf "%%s\\n" "${FAKE_GH_OUT:-[]}"\n' > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH"

FAILS=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/       /'; FAILS=1; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing: $3
$2" ;; esac; }
hasnt() { case "$2" in *"$3"*) fail "$1" "unexpected: $3
$2" ;; *) pass "$1" ;; esac; }
eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got '$2', expected '$3'"; fi; }
ok() { local n="$1"; shift; if "$@"; then pass "$n"; else fail "$n" "failed: $*"; fi; }
finish() { exit "$FAILS"; }

# new_repo <folder>: a clone at <folder>/app with one pushed commit on main.
new_repo() {
  mkdir -p "$1"
  git init -q --bare "$1/origin.git"
  git -C "$1/origin.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$1/origin.git" "$1/app" 2>/dev/null
  git -C "$1/app" checkout -q -B main
  commit "$1/app" init
  git -C "$1/app" push -q origin main
}
commit() { echo "$2" >> "$1/$2.txt"; git -C "$1" add -A; git -C "$1" commit -qm "$2"; }

# fake_gh_json: make `gh` answer from $TMP/gh/<command>-<subcommand>.json (for
# example pr-view.json, or fail with the text of pr-view.json.err) and apply -q/--jq filters with jq, like the real gh.
fake_gh_json() {
  mkdir -p "$TMP/gh"
  cat > "$TMP/bin/gh" <<GH
#!/bin/bash
# A commit status is written to $TMP/gh/statuses, or refused when statuses.err exists.
# on-status runs once, right after a status is set.
case "\$*" in "api repos/{owner}/{repo}/statuses/"*) [ ! -f "$TMP/gh/statuses.err" ] || exit 1; echo "\$*" | sed 's#.*/statuses/##' >> "$TMP/gh/statuses"; [ ! -f "$TMP/gh/on-status" ] || { mv "$TMP/gh/on-status" "$TMP/gh/hook"; . "$TMP/gh/hook"; }; exit 0 ;; esac
f="$TMP/gh/\$1-\$2.json"; q=.
while [ \$# -gt 0 ]; do case "\$1" in -q|--jq) q="\$2"; shift ;; esac; shift; done
[ ! -f "\$f.err" ] || { cat "\$f.err" >&2; exit 1; }
[ -f "\$f" ] || exit 1
jq -r "\$q" "\$f"
GH
}

# gh_permission <login> <permission>: the answer of the fake `gh` for a person.
gh_permission() {
  mkdir -p "$TMP/gh/api-repos/{owner}/{repo}/collaborators/$1"
  printf '{"permission":"%s"}' "$2" > "$TMP/gh/api-repos/{owner}/{repo}/collaborators/$1/permission.json"
}

# state_of <repo>: the state folder of a repository.
state_of() { ( . "$SK/wt_lib.sh"; wt_init "$1"; printf '%s' "$STATE_ROOT" ); }
