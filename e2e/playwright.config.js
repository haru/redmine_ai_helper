import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "@playwright/test";
import { selectScenarios } from "./lib/selection.js";
import { BASE_URL, LOCALE } from "./lib/server.js";

const e2eDir = path.dirname(fileURLToPath(import.meta.url));
const pluginRoot = path.resolve(e2eDir, "..");

// The environment and the selection are validated here, while the config is
// evaluated, i.e. before webServer creates a database or starts a server (R-004).
const selection = selectScenarios(process.env);
// Workers are spawned after this point and inherit the selection.
process.env.E2E_SELECTION = JSON.stringify(selection);

export default defineConfig({
  testDir: e2eDir,
  testMatch: "tests/*.spec.js",
  outputDir: path.join(e2eDir, "test-results"),
  // One run at a time: model profile selection and the Think switch are global
  // AI Helper settings (R-005). No retries: a retry would repeat paid calls (FR-016).
  workers: 1,
  fullyParallel: false,
  retries: 0,
  // Longer than the 5 minute LLM wait of #12 (R-012).
  timeout: 7 * 60 * 1000,
  // The secret scan reporter must stay last: it checks the reports the others wrote.
  reporter: [
    ["list"],
    ["html", { outputFolder: path.join(e2eDir, "playwright-report"), open: "never" }],
    ["json", { outputFile: path.join(e2eDir, "playwright-report", "report.json") }],
    ["./lib/secret_scan_reporter.js"],
  ],
  globalTeardown: "./global-teardown.js",
  use: {
    baseURL: BASE_URL,
    locale: LOCALE,
    // No traces or video: they would record the API key typed into the form (R-009).
    trace: "off",
    video: "off",
    screenshot: "only-on-failure",
    // A stuck click or fill must fail in seconds, not at the 7 minute test
    // timeout. The first request of a page in development mode loads code, so
    // navigation gets a longer limit.
    actionTimeout: 30000,
    navigationTimeout: 90000,
    launchOptions: { executablePath: "/usr/bin/chromium" },
  },
  webServer: {
    command: "bash e2e/server/start.sh",
    cwd: pluginRoot,
    url: `${BASE_URL}/login`,
    // Never reuse a server (R-003). Playwright only notices one that answers
    // the URL with a success status, so start.sh itself refuses to start when
    // anything listens on the port.
    reuseExistingServer: false,
    timeout: 300000,
    gracefulShutdown: { signal: "SIGTERM", timeout: 10000 },
    stderr: "pipe",
  },
});
