// Playwright fixtures of the E2E suite: logged-in pages for the admin and the
// non-admin E2E user, and the LLM call counter (R-006).
import path from "node:path";
import { fileURLToPath } from "node:url";
import { test as base, expect } from "@playwright/test";
import { readCalls, countCalls } from "../lib/llm_calls.js";
import { BASE_URL, LOCALE } from "../lib/server.js";

const e2eDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

/** File written by e2e/server/llm_call_recorder.rb. */
export const CALLS_FILE = path.join(e2eDir, ".run", "llm_calls.jsonl");

/** Fixed local password of both users, set by e2e/server/seed.rb. */
export const PASSWORD = "e2e-local-password-1";

export { BASE_URL, LOCALE };

/** Login names created by e2e/server/seed.rb. */
export const ADMIN_LOGIN = "admin";
export const USER_LOGIN = "e2e-user";

/**
 * @returns {{scenarios: object[], skipped: object[], providers: Record<string, object>}} the selection evaluated by playwright.config.js
 * @throws {Error} when E2E_SELECTION is unset or does not have the selection's shape
 */
export function loadSelection() {
  const raw = process.env.E2E_SELECTION;
  if (raw === undefined) {
    throw new Error("E2E_SELECTION is not set; run the suite through playwright.config.js");
  }
  return parseSelection(raw);
}

/**
 * The selection crosses a process boundary as JSON, so its shape is checked
 * where it is read back.
 * @param {string} raw - JSON text of the selection
 * @returns {{scenarios: object[], skipped: object[], providers: Record<string, object>}} the selection
 * @throws {Error} when the text is not JSON or the fields are not an array, an array and an object
 */
export function parseSelection(raw) {
  let selection;
  try {
    selection = JSON.parse(raw);
  } catch (error) {
    throw new Error(`E2E_SELECTION is not valid JSON (${error.message})`, { cause: error });
  }
  const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);
  if (!isObject(selection) || !Array.isArray(selection.scenarios) || !Array.isArray(selection.skipped) || !isObject(selection.providers)) {
    throw new Error("E2E_SELECTION must be an object with array fields scenarios and skipped and an object providers");
  }
  return selection;
}

/**
 * Logs in through the login form in a fresh browser context.
 * @param {import("@playwright/test").Browser} browser - browser to open the context in
 * @param {object} options - context options (baseURL, locale)
 * @param {string} login - ADMIN_LOGIN or USER_LOGIN
 * @returns {Promise<import("@playwright/test").Page>} the logged-in page
 */
export async function openLoggedInPage(browser, options, login) {
  if (login !== ADMIN_LOGIN && login !== USER_LOGIN) {
    throw new Error(`unknown E2E login "${login}"`);
  }
  const context = await browser.newContext(options);
  try {
    const page = await context.newPage();
    await page.goto("/login");
    await page.locator("#username").fill(login);
    await page.locator("#password").fill(PASSWORD);
    await page.locator("#login-submit").click();
    await expect(page.locator("#account .user-login")).toHaveText(`@${login}`);
    return page;
  } catch (error) {
    await context.close();
    throw error;
  }
}

/**
 * Takes a screenshot of a page for a failed test (the built-in
 * screenshot option only covers the default `page` fixture).
 * @param {import("@playwright/test").TestInfo} testInfo - current test
 * @param {import("@playwright/test").Page} page - page to capture
 * @param {string} name - attachment name
 */
async function attachScreenshotOnFailure(testInfo, page, name) {
  if (testInfo.status !== testInfo.expectedStatus) {
    await testInfo.attach(name, { body: await page.screenshot(), contentType: "image/png" });
  }
}

/**
 * Screenshots a failed test's page and closes its context. The context is
 * closed even when the screenshot throws; every error is rethrown (CRF-110).
 * @param {import("@playwright/test").TestInfo} testInfo - current test
 * @param {import("@playwright/test").Page} page - page to release
 * @param {string} name - attachment name
 */
async function releasePage(testInfo, page, name) {
  const errors = [];
  try {
    await attachScreenshotOnFailure(testInfo, page, name);
  } catch (error) {
    errors.push(error);
  }
  try {
    await page.context().close();
  } catch (error) {
    errors.push(error);
  }
  if (errors.length === 1) {
    throw errors[0];
  }
  if (errors.length > 1) {
    throw new AggregateError(errors, `releasing ${name} failed`);
  }
}

/**
 * @param {string} login - ADMIN_LOGIN or USER_LOGIN
 * @param {string} name - screenshot attachment name
 * @returns {Function} Playwright fixture function that provides a logged-in page
 */
function loggedInPage(login, name) {
  return async ({ browser, baseURL, locale }, use, testInfo) => {
    const page = await openLoggedInPage(browser, { baseURL, locale }, login);
    await use(page);
    await releasePage(testInfo, page, name);
  };
}

export const test = base.extend({
  /** Provider under test (set with test.use in a provider suite); null for support tests. */
  provider: [null, { option: true }],

  adminPage: loggedInPage(ADMIN_LOGIN, "admin-page"),

  userPage: loggedInPage(USER_LOGIN, "user-page"),

  /**
   * LLM calls made since the test started. `all()` lists them; `counts()`
   * classifies them into Base / Think / other / failed for the provider under test.
   */
  llmCalls: async ({ provider }, use) => {
    const before = readCalls(CALLS_FILE).length;
    const all = () => readCalls(CALLS_FILE).slice(before);
    await use({
      all,
      counts: () => {
        const config = provider && loadSelection().providers[provider];
        if (!config) {
          throw new Error(`llmCalls.counts() needs a selected provider, got "${provider}"`);
        }
        return countCalls(all(), config);
      },
    });
  },
});

export { expect };
