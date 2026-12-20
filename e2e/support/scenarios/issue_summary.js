// Feature #3 issue summary: open the collapsed summary fieldset on the issue
// page and generate the summary.
import { expect } from "@playwright/test";
import { expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function issueSummary({ userPage, llmCalls }) {
  await userPage.goto("/issues/1");
  await userPage.locator("#ai-helper-summary-fields legend").click();
  const button = userPage.locator("#ai-helper-summary-button");
  await expect(button).toBeVisible();
  await button.click();
  // After the stream ends the summary is re-read from the cache and rendered
  // by ai_helper/issues/_summary.html.erb.
  await expectAnswer(userPage.locator("#ai-helper-summary-area .ai-helper-summary-body"));
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
