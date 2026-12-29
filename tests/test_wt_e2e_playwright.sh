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

# Known failures are listed in a copy of the factory, not in the repository.
mkdir "$TMP/factory"; cp -R "$ROOT/scripts" "$ROOT/skills" "$TMP/factory/"
COPY="$TMP/factory/skills/04-ship/issue-solving"
known() { printf '%s\n' "$1" > "$COPY/references/known_failures.txt"; }
spec() { rm -rf tests/e2e/*; { echo "import { test, expect } from '@playwright/test';"; cat; } > "tests/e2e/$1"; }
e2e() { out="$("$COPY/scripts/wt_e2e.sh" 9 2>&1)"; rc=$?; }

spec serial.spec.ts <<'TS'
test.describe.configure({ mode: 'serial' });
test('known first', () => { expect(1).toBe(2); });
test('real regression', () => { expect(1).toBe(2); });
test('another', () => { });
TS
known "serial.spec.ts :: known first"; e2e
eq "known failure stops serial tests: rejected" "$rc" 1
has "known failure stops serial tests: counted" "$out" "not run: 2  failed: 1  known: 1  NEW: 0"
has "known failure stops serial tests: listed" "$out" "NOT RUN serial.spec.ts [] real regression"

spec skips.spec.ts <<'TS'
test('known failure', () => { expect(1).toBe(2); });
test('passes', () => { });
test.skip('static skip', () => { });
test.fixme('fixme', () => { });
test('skip while running', () => { test.skip(true, 'not here'); });
test.describe('group', () => {
  test.beforeAll(() => { test.skip(true, 'not here'); });
  test('skip in beforeAll 1', () => { });
  test('skip in beforeAll 2', () => { });
});
TS
known "skips.spec.ts :: known failure"; e2e
eq "known failure and intentional skips: accepted" "$rc" 0
has "known failure and intentional skips: counted" "$out" "passed: 1  flaky: 0  skipped: 5  not run: 0  failed: 1  known: 1"

spec main.spec.ts <<'TS'
test('needs the setup', () => { });
TS
printf "import { test } from '@playwright/test';\ntest('prepare', () => { throw new Error('no'); });\n" > tests/e2e/prepare.setup.ts
echo "export default { projects: [{ name: 'setup', testMatch: /setup/ }, { name: 'main', testMatch: /spec/, dependencies: ['setup'] }] };" > playwright.config.ts
known "prepare.setup.ts :: prepare"; e2e
eq "known failure in a setup project: rejected" "$rc" 1
has "known failure in a setup project: lists the test" "$out" "NOT RUN main.spec.ts [main] needs the setup"
finish
