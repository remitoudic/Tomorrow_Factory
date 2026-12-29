#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
STATE="$XDG_CACHE_HOME/code-factory-wt"
export FACTORY_PORT_START=23000
up() { out="$("$SK/wt_up.sh" "$@" 2>&1)"; rc=$?; }
# shellcheck disable=SC1090
val() { ( . "$STATE/$1/env"; eval "printf '%s' \"\$$2\"" ); }

up 1 demo --worktree-only; up 2 demo --worktree-only
n="$( (cat "$STATE/1/ports" "$STATE/2/ports") | cut -d= -f2 | sort -u | wc -l | tr -d ' ')"
eq "two worktrees: four different ports" "$n" 4
eq "default app address uses the port" "$(val 1 BASE_URL)" "http://localhost:$(val 1 APP_PORT)"
before="$(cat "$STATE/1/ports")"; up 1 --worktree-only
eq "second run keeps the ports" "$(cat "$STATE/1/ports")" "$before"

# Parallel reservations and a port that is already in use.
/usr/bin/python3 -c 'import socket,time; s=socket.socket(); s.bind(("127.0.0.1",23100)); s.listen(); print("up",flush=True); time.sleep(30)' > "$TMP/busy" & BUSY=$!
until [ -s "$TMP/busy" ]; do sleep 0.1; done
pids=""; for i in 1 2 3 4 5 6 7 8; do "$SK/allocate_ports.py" "$STATE/p$i/ports" "$STATE" 23100 APP_PORT BACKEND_PORT & pids="$pids $!"; done; wait $pids
n="$(cat "$STATE"/p*/ports | cut -d= -f2 | sort -u | wc -l | tr -d ' ')"
eq "eight parallel runs: sixteen different ports" "$n" 16
hasnt "a port in use is skipped" "$(cat "$STATE"/p*/ports)" "=23100"
kill "$BUSY" 2>/dev/null; wait "$BUSY" 2>/dev/null

export FACTORY_APP_URL="http://localhost:{APP_PORT}/app" FACTORY_HEALTH_URL="http://127.0.0.1:{BACKEND_PORT}/health"
up 3 demo --worktree-only
eq "app template is filled in" "$(val 3 BASE_URL)" "http://localhost:$(val 3 APP_PORT)/app"
eq "backend address has no health path" "$(val 3 BACKEND_URL)" "http://127.0.0.1:$(val 3 BACKEND_PORT)"
FACTORY_APP_URL="http://localhost:3000" up 3 --worktree-only
has "fixed address: warning" "$out" "FACTORY_APP_URL has a fixed address"
up 3 --worktree-only
# shellcheck disable=SC2089,SC2090
FACTORY_LINT_CMD='echo "url=$FACTORY_APP_URL"'; export FACTORY_LINT_CMD
has "commands see the worktree's address" "$("$SK/wt_test.sh" 3 --lint)" "url=http://localhost:$(val 3 APP_PORT)/app"

# A stack that really serves the health address.
export FACTORY_STACK_UP_CMD='mkdir -p "$TMP/www"; echo ok > "$TMP/www/health"; (/usr/bin/python3 -m http.server "$BACKEND_PORT" --bind 127.0.0.1 --directory "$TMP/www" >/dev/null 2>&1 & echo $! > "$TMP/pid"); echo "project=$COMPOSE_PROJECT_NAME"'
export TMP FACTORY_HEALTH_TIMEOUT_SECONDS=20
up 3; eq "app responds: succeeds" "$rc" 0
has "app responds: READY" "$out" "READY $TMP/a/wt-3"
P3="$(printf '%s\n' "$out" | sed -n 's/^project=//p')"; kill "$(cat "$TMP/pid")"
up 4 demo; P4="$(printf '%s\n' "$out" | sed -n 's/^project=//p')"; kill "$(cat "$TMP/pid")"
ok "each worktree has its own Compose project" test -n "$P3" -a "$P3" != "$P4"
export FACTORY_STACK_DOWN_CMD='echo "down=$COMPOSE_PROJECT_NAME"'
has "wt_down uses the same Compose project" "$("$SK/wt_down.sh" 3)" "down=$P3"
FACTORY_STACK_UP_CMD=true FACTORY_HEALTH_TIMEOUT_SECONDS=1 up 3
ok "app does not respond: fails" test "$rc" != 0
has "app does not respond: names the address" "$out" "did not respond at http://127.0.0.1:"
hasnt "app does not respond: no READY" "$out" "READY"

up 3 --reset-db; ok "--reset-db without a command: fails" test "$rc" != 0
has "--reset-db without a command: names the setting" "$out" "FACTORY_DB_RESET_CMD"
hasnt "--reset-db without a command: starts nothing" "$out" "project="
FACTORY_DB_RESET_CMD='echo "reset $COMPOSE_PROJECT_NAME"' up 3 --reset-db; kill "$(cat "$TMP/pid")"
has "--reset-db: runs the command for this worktree" "$out" "reset $P3"
has "--reset-db: starts the stack again" "$out" "READY"
unset FACTORY_STACK_UP_CMD

# .env is copied only when git ignores it.
echo "SECRET=1" > .env; up 5 demo --worktree-only
ok ".env not ignored: not copied" test ! -e "$TMP/a/wt-5/.env"
has ".env not ignored: warning" "$out" ".env was not copied"
echo .env > .gitignore; git add .gitignore; git commit -qm ignore; git push -q origin main
up 6 demo --worktree-only; ok ".env ignored: copied" test -f "$TMP/a/wt-6/.env"

for o in $(grep -rhoE 'wt_up\.sh[^`]*' "$ROOT/skills" --include=*.md | grep -oE -- '--[a-z-]+' | sort -u); do
  ok "documented option $o exists" grep -q -- "    $o)" "$SK/wt_up.sh"
done
finish
