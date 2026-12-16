// Assertions shared by every feature scenario (contracts/e2e-runner.md
// "Per-scenario assertions"). LLM answer text is never compared to an expected
// string (FR-013).
import { expect } from "@playwright/test";

/** How long to wait for an LLM answer (R-012). */
export const LLM_TIMEOUT = 3 * 60 * 1000;
/** How long to wait for the health report, which uses the Think model (R-012). */
export const THINK_LLM_TIMEOUT = 5 * 60 * 1000;

/**
 * Plugin error elements: the generic and the assignee-suggestion error
 * classes, the flash error, the error explanation block (not hidden) and the
 * summary areas' error div.
 */
const ERROR_SELECTOR = [
  ".ai-helper-error",
  ".ai-helper-suggest-assignee-error",
  ".flash.error",
  "#errorExplanation:not([hidden])",
  "[id$='-summary-area'] .error",
].join(", ");

/** Start of the error texts the plugin's JavaScript writes into a result element. */
export const ERROR_TEXT = /^\s*(Error:|An error (has )?occurred)/;

/**
 * Asserts the result element is visible and has text, and that the text is not
 * an error message streamed by the server ("Error: ...", "An error has
 * occurred", the plugin's "An error occurred"). The text is never compared
 * with an expected answer.
 * @param {import("@playwright/test").Locator} locator - element that shows the result
 * @param {{timeout?: number}} [options] - wait for the LLM answer
 */
export async function expectAnswer(locator, { timeout = LLM_TIMEOUT } = {}) {
  await expect(locator).toBeVisible({ timeout });
  await expect(locator).toHaveText(/\S/, { timeout });
  await expect(locator).not.toHaveText(ERROR_TEXT, { timeout: 1000 });
}

/**
 * Asserts the page shows no AI Helper error element.
 * @param {import("@playwright/test").Page} page - page under test
 */
export async function expectNoAiHelperError(page) {
  await expect(page.locator(ERROR_SELECTOR)).toHaveCount(0);
}

/**
 * Asserts the Base/Think call counts of the test so far (R-006, R-007).
 * @param {{counts: () => {base: number, think: number, other: number, failed: number}}} llmCalls - the llmCalls fixture
 * @param {{think: 0|1}} expectation - think 0: Base model called, Think model never; think 1 (health report only): Think model called exactly once
 */
export function expectCalls(llmCalls, { think }) {
  if (think !== 0 && think !== 1) {
    throw new Error(`expectCalls: think must be 0 or 1, got ${think}`);
  }
  const counts = llmCalls.counts();
  // A provider error is shown as an ordinary message, so it is caught here.
  expect(counts.failed, "LLM calls that raised an error").toBe(0);
  expect(counts.other, "calls to a model that is neither Base nor Think").toBe(0);
  expect(counts.think, "Think model calls").toBe(think);
  if (think === 0) {
    // The answer came from the LLM. #12 is excluded: it calls only think_chat.
    expect(counts.base, "Base model calls").toBeGreaterThanOrEqual(1);
  }
}
