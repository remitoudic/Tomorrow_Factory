#!/usr/bin/env bash
# Two real Compose stacks side by side. Needs Docker; CI always runs it.
export DOCKER_CONFIG="${DOCKER_CONFIG:-$HOME/.docker}"
. "$(dirname "$0")/lib.sh"
if ! docker compose version >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  if [ -n "${CI:-}" ] && [ "$(uname -s)" = Linux ]; then
    fail "Docker is required in CI"
  else
    echo "SKIP: Docker is not available"
  fi
  finish
fi
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
# The fixed project name is deliberate: worktrees must not share it.
cat > compose.yml <<'YML'
name: shared-name
services:
  app:
    image: python:3.12-slim
    init: true
    command: sh -c "mkdir -p /www && echo app > /www/index.html && exec python -m http.server 80 -d /www"
    ports: ["${APP_PORT:-3000}:80"]
  api:
    image: python:3.12-slim
    init: true
    command: sh -c "echo ok > /data/health && exec python -m http.server 80 -d /data"
    ports: ["${BACKEND_PORT:-8000}:80"]
    volumes: ["data:/data"]
volumes:
  data:
YML
git add -A; git commit -qm compose; git push -q origin main
# Use the commands from the example configuration.
grep -E '^FACTORY_(STACK|DB|APP|BACKEND|HEALTH)_' "$ROOT/factory.config.example.env" | grep -v TEST > factory.config.env
export FACTORY_PORT_START=24000
trap '"$SK/wt_down.sh" 1 >/dev/null 2>&1; "$SK/wt_down.sh" 2 >/dev/null 2>&1; rm -rf "$TMP"' EXIT
STATE="$XDG_CACHE_HOME/code-factory-wt"
# shellcheck disable=SC1090
url() { ( . "$STATE/$1/env"; eval "printf '%s' \"\$$2\"" ); }
get() { curl -fsS --max-time 5 "$1" 2>/dev/null; }

docker image inspect python:3.12-slim >/dev/null 2>&1 || docker pull -q python:3.12-slim >/dev/null
"$SK/wt_up.sh" 1 demo > "$TMP/up1" 2>&1 & p1=$!
"$SK/wt_up.sh" 2 demo > "$TMP/up2" 2>&1 & p2=$!
wait "$p1"; r1=$?; wait "$p2"; r2=$?
[ "$r1$r2" = 00 ] && pass "both stacks start in parallel" || { fail "both stacks start in parallel" "$(tail -5 "$TMP/up1" "$TMP/up2")"; finish; }
eq "app 1 responds" "$(get "$(url 1 BASE_URL)")" app
eq "app 2 responds" "$(get "$(url 2 BASE_URL)")" app

# shellcheck disable=SC1090,SC1091
in_api() { ( . "$STATE/$1/env"; . "$SK/wt_lib.sh"; wt_init "$TMP/a/app"; use_worktree_env "$1"; cd "$TMP/a/wt-$1" && docker compose exec -T api sh -c "$2" ); }
in_api 2 "echo kept > /data/note"
in_api 1 "echo gone > /data/note"
"$SK/wt_up.sh" 1 --reset-db >"$TMP/reset1" 2>&1; eq "--reset-db of 1 succeeds" "$?" 0
eq "--reset-db of 1: its own data is deleted" "$(get "$(url 1 BACKEND_URL)/note")" ""
eq "--reset-db of 1: data of 2 is kept" "$(get "$(url 2 BACKEND_URL)/note")" kept

# Manual commands after sourcing the env file of worktree 1.
manual() { ( . "$STATE/1/env"; "$@" ); }
eq "manual docker compose: finds the two services of 1" "$(manual bash -c "cd '$TMP/a/wt-1' && docker compose ps -q | wc -l | tr -d ' '")" 2
main_cmd="$(sed -n 's/^ *(\(unset APP_PORT.*\); cd .*FACTORY_STACK_UP_CMD:?.*/\1/p' "$ROOT/skills/03-verify/run-e2e-local/SKILL.md")"
has "documented command for the main stack: main project and ports" "$(manual bash -c "$main_cmd; docker compose config --format json" | tr -d ' \n')" '"name":"shared-name"'
hasnt "documented command for the main stack: no worktree port" "$(manual bash -c "$main_cmd; docker compose config")" "$(url 1 APP_PORT)"

"$SK/wt_down.sh" 1 >/dev/null 2>&1
eq "stopping 1: it no longer responds" "$(get "$(url 1 BASE_URL)")" ""
eq "stopping 1: app 2 still responds" "$(get "$(url 2 BASE_URL)")" app
eq "stopping 1: data of 2 is kept" "$(get "$(url 2 BACKEND_URL)/note")" kept

before="$(url 2 BASE_URL)"
"$SK/wt_up.sh" 2 --restart >"$TMP/restart" 2>&1; eq "--restart succeeds" "$?" 0
eq "--restart keeps the address" "$(url 2 BASE_URL)" "$before"
eq "--restart keeps the data" "$(get "$(url 2 BACKEND_URL)/note")" kept
"$SK/wt_up.sh" 2 --reset-db >"$TMP/reset" 2>&1; eq "--reset-db succeeds" "$?" 0
eq "--reset-db deletes the data" "$(get "$(url 2 BACKEND_URL)/note")" ""

# A fixed volume name would be shared with the main checkout.
printf '    name: shared-data\n' >> "$TMP/a/wt-1/compose.yml"
out="$("$SK/wt_up.sh" 1 2>&1)"; ok "fixed volume name: wt_up fails" test "$?" != 0
has "fixed volume name: named" "$out" "name 'shared-data' of volume 'data'"
eq "fixed volume name: nothing is started" "$(get "$(url 1 BASE_URL)")" ""
ok "fixed volume name: no volume is created" test -z "$(docker volume ls -q --filter name=^shared-data\$)"
finish
