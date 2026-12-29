#!/usr/bin/env bash
# The Compose plugin is found through the real home folder.
export DOCKER_CONFIG="${DOCKER_CONFIG:-$HOME/.docker}"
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
/usr/bin/python3 -c 'import socket,time; s=socket.socket(); s.bind(("127.0.0.1",0)); s.listen(); print(s.getsockname()[1],flush=True); time.sleep(30)' > "$TMP/busy" & BUSY=$!
until [ -s "$TMP/busy" ] || ! kill -0 "$BUSY" 2>/dev/null; do sleep 0.1; done; PORT="$(cat "$TMP/busy")"
pids=""; for i in 1 2 3 4 5 6 7 8; do "$SK/allocate_ports.py" "$STATE/p$i/ports" "$STATE" "$PORT" APP_PORT BACKEND_PORT & pids="$pids $!"; done; wait $pids
n="$(cat "$STATE"/p*/ports | cut -d= -f2 | sort -u | wc -l | tr -d ' ')"
eq "eight parallel runs: sixteen different ports" "$n" 16
hasnt "a port in use is skipped" "$(cat "$STATE"/p*/ports)" "=$PORT"
kill "$BUSY" 2>/dev/null; wait "$BUSY" 2>/dev/null

export FACTORY_APP_URL="http://localhost:{APP_PORT}/app" FACTORY_HEALTH_URL="http://127.0.0.1:{BACKEND_PORT}/health"
up 3 demo --worktree-only
eq "app template is filled in" "$(val 3 BASE_URL)" "http://localhost:$(val 3 APP_PORT)/app"
eq "backend address has no health path" "$(val 3 BACKEND_URL)" "http://127.0.0.1:$(val 3 BACKEND_PORT)"
FACTORY_APP_URL="http://localhost:3000" up 3 --worktree-only
has "fixed address: warning" "$out" "FACTORY_APP_URL has a fixed address"
up 3 --worktree-only
FACTORY_LINT_CMD='echo url=$FACTORY_APP_URL'; export FACTORY_LINT_CMD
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

# Fixed addresses: another app could answer there.
export FACTORY_STACK_UP_CMD='echo STARTED'
for setting in FACTORY_APP_URL FACTORY_BACKEND_URL FACTORY_HEALTH_URL; do
  out="$(export "$setting=http://localhost:3000/health"; "$SK/wt_up.sh" 7 demo 2>&1)"; rc=$?
  ok "fixed $setting: fails" test "$rc" != 0
  has "fixed $setting: named" "$out" "$setting has a fixed address"
  hasnt "fixed $setting: starts nothing" "$out" "STARTED"
done
FACTORY_BACKEND_URL="http://localhost:8000" up 7 demo --worktree-only
eq "fixed address with --worktree-only: only a warning" "$rc" 0
FACTORY_STACK_UP_CMD="echo RAN" FACTORY_HEALTH_URL="http://localhost:8000/health?wt={BACKEND_PORT}" up 7
ok "placeholder only in the path: fails" test "$rc" != 0
has "placeholder only in the path: named" "$out" "FACTORY_HEALTH_URL has a fixed address"
for cmd in "/usr/local/bin/docker compose down -v" "/usr/local/bin/docker --context x compose up" "/opt/docker-compose up -d" "cd x && A=1 sudo /usr/bin/docker compose up"; do
  FACTORY_STACK_UP_CMD="$cmd" up 7; ok "'$cmd': fails" test "$rc" != 0; has "'$cmd': refused" "$out" "calls Docker with a full path"
done
FACTORY_HEALTH_TIMEOUT_SECONDS=1 FACTORY_STACK_UP_CMD="ls infra/docker && echo; echo STARTED" up 7; hasnt "folder named docker: not refused" "$out" "full path"
FACTORY_HEALTH_TIMEOUT_SECONDS=1 FACTORY_STACK_UP_CMD="echo compose --project-directory infra/docker --env-file .env up" up 7
has "folder named docker before a flag: not refused" "$out" "compose --project-directory infra/docker --env-file .env up"
hasnt "  and no message about a full path" "$out" "full path"
FACTORY_HEALTH_URL="localhost:{BACKEND_PORT}/health" up 7 --worktree-only
eq "health address without http://: backend has no path" "$(val 7 BACKEND_URL)" "localhost:$(val 7 BACKEND_PORT)"

export FACTORY_STACK_DOWN_CMD='echo STOPPED' FACTORY_HEALTH_TIMEOUT_SECONDS=1
up 7 --restart
hasnt "--restart without a restart command: never runs the stop command" "$out" "STOPPED"
has "--restart without a restart command: runs the start command" "$out" "STARTED"
FACTORY_STACK_RESTART_CMD='echo RESTARTED' up 7 --restart
has "--restart: runs the restart command" "$out" "RESTARTED"
hasnt "--restart: does not run the start command" "$out" "STARTED
STARTED"

REAL_DOCKER="$(command -v docker || true)"
# Compose files with names that all stacks share. The fake docker prints $COMPOSE_JSON.
printf '#!/bin/bash\necho "$*" >> "%s"\ncase "$*" in *config*) printf "%%s" "$COMPOSE_JSON" ;; *) echo "RAN $*" ;; esac\n' "$TMP/docker.log" > "$TMP/bin/docker"; chmod +x "$TMP/bin/docker"
P7="$(val 7 COMPOSE_PROJECT_NAME)"
has "env file: names the Compose project" "$P7" "wt-app-"
export FACTORY_STACK_UP_CMD='cd . && docker compose -f "my stack.yml" --profile dev up -d' FACTORY_STACK_DOWN_CMD="docker compose down -v"
shared() { # shared <label> <expected text> <json>
  export COMPOSE_JSON="$3"; up 7
  ok "$1: fails" test "$rc" != 0
  has "$1: named" "$out" "$2"; hasnt "$1: starts nothing" "$out" "RAN"
  out="$("$SK/wt_down.sh" 7 2>&1)"; ok "$1: wt_down fails" test "$?" != 0
  hasnt "$1: wt_down stops nothing" "$out" "RAN"
}
shared "fixed volume name" "name 'pgdata' of volume 'db'" "{\"name\":\"$P7\",\"volumes\":{\"db\":{\"name\":\"pgdata\"}}}"
shared "volume of worktree 70" "name '${P7}0_db' of volume 'db'" "{\"name\":\"$P7\",\"volumes\":{\"db\":{\"name\":\"${P7}0_db\"}}}"
shared "fixed network name" "name 'net' of network 'default'" "{\"name\":\"$P7\",\"networks\":{\"default\":{\"name\":\"net\"}}}"
shared "fixed container name" "container_name 'db' of service 'pg'" "{\"name\":\"$P7\",\"services\":{\"pg\":{\"container_name\":\"db\"}}}"
shared "fixed project name" "project name 'other'" '{"name":"other"}'
has "Compose is read with the flags of the command" "$(cat "$TMP/docker.log")" "compose -f my stack.yml --profile dev --profile * config --format json"
export COMPOSE_JSON="{\"name\":\"$P7\",\"services\":{\"pg\":{}},\"volumes\":{\"db\":{\"name\":\"${P7}_db\"},\"cache\":{\"name\":\"cache\",\"external\":true}},\"networks\":{\"default\":{\"name\":\"${P7}_default\"}}}"
up 7; has "own names and an external volume: starts" "$out" "RAN compose -f my stack.yml"
has "own names: wt_down stops" "$("$SK/wt_down.sh" 7 2>&1)" "RAN compose down -v"
export COMPOSE_JSON=broken; up 7
ok "unreadable Compose file: fails" test "$rc" != 0
hasnt "unreadable Compose file: starts nothing" "$out" "RAN"
FACTORY_STACK_UP_CMD="docker ps; docker compose version" up 7
has "other docker commands: not affected" "$out" "RAN ps
RAN compose version"

# Real Compose reads the file that each call uses. Nothing is started: only its config
# command reaches the real program.
if [ -n "$REAL_DOCKER" ] && "$REAL_DOCKER" compose version >/dev/null 2>&1; then
  printf '#!/bin/bash\ncase "$*" in *" config "*) exec "%s" "$@" ;; *) echo "RAN $*" ;; esac\n' "$REAL_DOCKER" > "$TMP/bin/docker"
  mkdir -p "$TMP/a/wt-7/sub"
  printf 'services: {a: {image: x}}\n' > "$TMP/a/wt-7/compose.yml"
  printf 'services: {a: {image: x, volumes: ["data:/d"], profiles: ["dev"]}}\nvolumes: {data: {name: pgdata}}\n' | tee "$TMP/a/wt-7/dev.yml" > "$TMP/a/wt-7/sub/compose.yml"
  printf 'up:\n\t@docker compose -f dev.yml up -d\n' > "$TMP/a/wt-7/Makefile"
  FACTORY_STACK_UP_CMD="docker compose up -d" up 7; has "real Compose, own names: starts" "$out" "RAN compose up -d"
  for cmd in "COMPOSE_FILE=dev.yml docker compose up -d" "export COMPOSE_FILE=dev.yml; docker compose up -d" "cd sub && docker compose up -d" \
    "docker --context default compose -f dev.yml up -d" 'docker compose -f ${DEV_FILE:-dev.yml} up -d' "make up" "COMPOSE_PROJECT_NAME=other docker compose up -d" "docker compose -p other up -d" \
    "docker compose -p other run --rm a psql -h db" "docker compose -p other exec -T a dropdb app" "cat dev.yml | docker compose -f - up -d"; do
    FACTORY_STACK_UP_CMD="$cmd" up 7
    ok "'$cmd': fails" test "$rc" != 0
    has "'$cmd': refused" "$out" "refused a Compose command"; hasnt "'$cmd': starts nothing" "$out" "RAN"
  done
  printf '#!/bin/bash\ncase "$*" in *" config "*) exec "%s" "$@" ;; *) echo "RAN $*"; cat ;; esac\n' "$REAL_DOCKER" > "$TMP/bin/docker"
  FACTORY_STACK_UP_CMD="cat compose.yml | docker compose -f - up -d" up 7
  has "Compose file from the standard input: still reaches the real call" "$out" "RAN compose -f - up -d
services: {a: {image: x}}"
  rm "$TMP/a/wt-7/compose.yml"
  FACTORY_STACK_UP_CMD='docker compose -p "$COMPOSE_PROJECT_NAME" down </dev/null' up 7
  has "no Compose file, own project: allowed" "$out" "RAN compose -p $(val 7 COMPOSE_PROJECT_NAME) down"
  FACTORY_STACK_UP_CMD='docker compose -p other down' up 7; hasnt "no Compose file, other project: refused" "$out" "RAN"
  FACTORY_STACK_UP_CMD='docker compose -pother down' up 7; hasnt "no Compose file, other project as -pNAME: refused" "$out" "RAN"
else
  echo "SKIP: real Compose cases, Docker Compose is not installed"
fi
rm -f "$TMP/bin/docker"
FACTORY_STACK_UP_CMD="false; touch '$TMP/continued'" up 7
ok "failing first step: fails" test "$rc" != 0
ok "failing first step: the next step does not run" test ! -e "$TMP/continued"
FACTORY_STACK_UP_CMD="" FACTORY_STACK_RESTART_CMD="echo RESTARTED" FACTORY_APP_URL="http://localhost:3000" up 7 --restart
hasnt "--restart with a fixed address: starts nothing" "$out" "RESTARTED"
FACTORY_HEALTH_URL="HTTP://localhost:{BACKEND_PORT}/health" up 7 --worktree-only
eq "health address with an uppercase scheme" "$(val 7 BACKEND_URL)" "HTTP://localhost:$(val 7 BACKEND_PORT)"

# Options in lines about wt_up, and in the list that explains them.
opts="$(grep -rhE 'wt_up\.sh|wt-up' "$ROOT/skills" --include=*.md | grep -oE '(wt_up\.sh|wt-up)[^|]*' | sed -E 's/(wt_down|wt_test|wt_e2e|clean_wt|ship_pr).*//' | grep -oE -- '--[a-z]+(-[a-z]+)*'; grep -hoE '^- `--[a-z-]+' "$ROOT/skills/04-ship/issue-solving/SKILL.md" | grep -oE -- '--[a-z-]+')"
for o in --restart --reset-db $(printf '%s\n' "$opts" | sort -u); do
  ok "documented option $o exists" grep -q -- "    $o)" "$SK/wt_up.sh"
done
finish
