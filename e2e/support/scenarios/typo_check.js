// Feature #8 typo check: run the check on a description with typos and wait
// for the correction to be displayed.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function typoCheck({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project/issues/new");
  await userPage.locator("#issue_description").fill("Ths is a tset with speling erors.");
  await userPage.locator("#ai-helper-typo-check-description-btn").click();
  await expect(userPage.locator(".ai-helper-typo-correction").first()).toBeVisible({ timeout: LLM_TIMEOUT });
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
