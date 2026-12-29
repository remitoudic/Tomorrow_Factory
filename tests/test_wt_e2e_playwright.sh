#!/usr/bin/env bash
# Runs the example FACTORY_E2E_CMD with real Playwright (no browser needed).
. "$(dirname "$0")/lib.sh"
command -v npm >/dev/null 2>&1 || { echo "SKIP: npm is not installed"; exit 0; }
new_repo "$TMP/a"; cd "$TMP/a/app" || exit 1
"$SK/wt_up.sh" 9 demo --worktree-only >/dev/null; cd "$TMP/a/wt-9" || exit 1
echo '{"private":true}' > package.json
npm install --silent --no-audit --no-fund @playwright/test@1.49.1 >"$TMP/npm.log" 2>&1 || { fail "npm install" "$(tail -5 "$TMP/npm.log")"; finish; }
mkdir -p tests/e2e
printf "import { test, expect } from '@playwright/test';\ntest('adds', () => { expect(1 + 1).toBe(Number(process.env.SUM || 2)); });\n" > tests/e2e/sum.spec.ts
FACTORY_E2E_CMD="$(sed -n 's/^FACTORY_E2E_CMD="\(.*\)"$/\1/p' "$ROOT/factory.config.example.env")"
export FACTORY_E2E_CMD

out="$("$SK/wt_e2e.sh" 9 2>&1)"; rc=$?
eq "example command, passing test: accepted" "$rc" 0
has "example command writes results" "$out" "passed: 1"
out="$(SUM=3 "$SK/wt_e2e.sh" 9 --spec sum.spec.ts 2>&1)"; rc=$?
ok "example command, failing test: rejected" test "$rc" != 0
has "failing test is reported as new" "$out" "NEW: 1"
finish
