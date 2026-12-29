#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
"$SK/wt_up.sh" 9 demo --worktree-only >/dev/null
JSON="$XDG_CACHE_HOME/code-factory-wt/9/e2e/results.json"; mkdir -p "$(dirname "$JSON")"

# result <file> <status>: write a Playwright-style report with one test.
result() { printf '{"suites":[{"file":"x.spec.ts","title":"x.spec.ts","specs":[{"title":"login works","file":"x.spec.ts","tests":[{"status":"%s"}]}]}]}' "$2" > "$1"; }
result "$TMP/pass.json" expected; result "$TMP/fail.json" unexpected; echo '{"suites":[]}' > "$TMP/empty.json"
# Use a copy of the scripts, so that the known-failures list can be changed.
cp -R "$ROOT/skills" "$ROOT/scripts" "$TMP/"
KNOWN="$TMP/skills/04-ship/issue-solving/references/known_failures.txt"
run() { out="$(FACTORY_E2E_CMD="$1" "$TMP/skills/04-ship/issue-solving/scripts/wt_e2e.sh" 9 2>&1)"; rc=$?; }
write() { printf 'cp %s/%s.json $PLAYWRIGHT_JSON_OUTPUT_NAME' "$TMP" "$1"; }

cp "$TMP/pass.json" "$JSON"; run "false"
ok "old results, command fails: rejected" test "$rc" != 0
has "old results, command fails: explained" "$out" "no E2E results were written"
hasnt "old results are not reported" "$out" "passed: 1"
cp "$TMP/pass.json" "$JSON"; run "true"
ok "command succeeds without results: rejected" test "$rc" != 0
has "command succeeds without results: names the reporter" "$out" "--reporter=line,json"

run "$(write pass)"; eq "all passed: accepted" "$rc" 0
run "$(write pass); (exit 1)"; ok "all passed but command failed: rejected" test "$rc" != 0
has "all passed but command failed: shows the exit code" "$out" "exit code 1"
run "$(write empty)"; ok "no tests in results: rejected" test "$rc" != 0

run "$(write fail); (exit 1)"; ok "new failure: rejected" test "$rc" != 0
has "new failure: counted" "$out" "NEW: 1"
echo "x.spec.ts :: login works" > "$KNOWN"
run "$(write fail); (exit 1)"; eq "known failure explains exit code 1: accepted" "$rc" 0
run "$(write fail); (exit 130)"; ok "known failure does not explain an interrupted run: rejected" test "$rc" != 0
finish
