// Feature #9 wiki summary: generate the summary of the seeded page E2E_Page.
import { expect } from "@playwright/test";
import { expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function wikiSummary({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project/wiki/E2E_Page");
  await userPage.locator("#ai-helper-wiki-summary-fields legend").click();
  const button = userPage.locator("#ai-helper-wiki-summary-button");
  await expect(button).toBeVisible();
  await button.click();
  await expectAnswer(userPage.locator("#ai-helper-wiki-summary-area .ai-helper-summary-body"));
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
