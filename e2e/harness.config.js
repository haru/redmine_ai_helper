import { defineConfig } from "@playwright/test";

// Unit tests of e2e/lib/* (no browser, no server, no LLM). `npm run e2e`
// runs them before the scenarios; the scenario config (playwright.config.js)
// starts a server and is not used here.
export default defineConfig({
  testDir: "./harness",
  testMatch: "*.spec.js",
  workers: 1,
  retries: 0,
  reporter: "list",
  outputDir: "./test-results/harness",
});
