/**
 * Template for manual UI verification screenshots using Playwright.
 *
 * Copy this template to a scratch directory, customize STEPS for your target
 * application's routes/login flow, then run from the worktree root:
 *   source "${FACTORY_STATE_ROOT:-$HOME/.cache/code-factory-wt}/<id>/env"
 *   node <scratchpad>/ui_checks.mjs <issue-id>
 *
 * Captures docs/testing/issue_<id>_manual_checks/stepN.png and writes pages.json
 * into $WT_LOG_DIR (never committed to git).
 */
import { execSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";

const ID = process.argv[2];
const RAW_BASE = process.env.BASE_URL || process.env.FACTORY_APP_URL;
if (!ID || !RAW_BASE) {
  console.error("usage: BASE_URL=<url> node ui_checks.mjs <issue-id>");
  process.exit(1);
}

const ROOT = process.cwd();
const BASE = RAW_BASE.replace(/\/$/, "");
const TEST_EMAIL = process.env.FACTORY_TEST_USER_EMAIL || "qa@example.com";
const TEST_PASSWORD = process.env.FACTORY_TEST_USER_PASSWORD || "change-me-local-only";
const OUT = path.join(ROOT, `docs/testing/issue_${ID}_manual_checks`);
mkdirSync(OUT, { recursive: true });

let STATE_DIR =
  process.env.WT_LOG_DIR ||
  path.join(os.homedir(), ".cache/code-factory-wt", ID);
try {
  mkdirSync(STATE_DIR, { recursive: true });
} catch {
  STATE_DIR = path.join(os.tmpdir(), "code-factory-checks", `issue-${ID}`);
  mkdirSync(STATE_DIR, { recursive: true });
}

const require = createRequire(path.join(ROOT, "package.json"));
const { chromium } = require("@playwright/test");

const browser = await chromium.launch({ headless: true });
const desktopCtx = await browser.newContext({
  ignoreHTTPSErrors: true,
  viewport: { width: 1280, height: 800 },
});
// Optional mobile context:
// const mobileCtx = await browser.newContext({
//   ignoreHTTPSErrors: true,
//   viewport: { width: 390, height: 844 },
// });

const pages = [];
async function shot(page, stepNum, title, meta = {}) {
  const image = path.join(OUT, `step${stepNum}.png`);
  await page.screenshot({ path: image });
  pages.push({
    image,
    title,
    action: meta.action || "",
    expect: meta.expect || "",
    note: "",
  });
  console.log(`SHOT step${stepNum}.png  ${title}`);
}

try {
  const page = await desktopCtx.newPage();
  await page.goto(`${BASE}/`);
  // Customize login / navigation steps using TEST_EMAIL and TEST_PASSWORD:
  await shot(page, 1, "1. Verify landing view", {
    action: `Open ${BASE}/`,
    expect: "Primary page renders cleanly without errors.",
  });
} finally {
  await browser.close();
}

const pdfPath = path.join(OUT, `issue-${ID}.pdf`);
const payload = JSON.stringify(
  {
    pdfPath,
    outDir: `docs/testing/issue_${ID}_manual_checks`,
    issue: ID,
    pages,
  },
  null,
  2
);
const pagesJsonPath = path.join(STATE_DIR, "pages.json");
writeFileSync(pagesJsonPath, payload);

const builder =
  process.env.FACTORY_BUILD_PDF_SCRIPT ||
  path.join(ROOT, "skills/03-verify/issue-testing/scripts/build_pdf.py");
execSync(`python3 ${JSON.stringify(builder)}`, {
  input: payload,
  stdio: ["pipe", "inherit", "inherit"],
});
console.log(`PDF ${pdfPath}`);
console.log(`PAGES ${pagesJsonPath}`);
console.log(
  `Rebuild after setting notes: python3 ${JSON.stringify(builder)} --write-report ${JSON.stringify(
    path.join(OUT, "report.md")
  )} < ${JSON.stringify(pagesJsonPath)}`
);
