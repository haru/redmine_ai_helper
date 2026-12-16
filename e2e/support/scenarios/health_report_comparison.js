// Feature #13 health report comparison: compare the two seeded reports (no LLM
// was used to create them) from the report history.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function healthReportComparison({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project/ai_helper/health_report");
  const compare = userPage.locator("#compare-reports-button");
  await expect(compare).toBeEnabled();
  await compare.click();
  // The analysis is streamed into the element; the export links are shown only
  // when it has ended, so the call is finished before the counts are read.
  await expect(userPage.locator("#ai-helper-comparison-export")).toBeVisible({ timeout: LLM_TIMEOUT });
  await expectAnswer(userPage.locator("#ai-helper-comparison-analysis"));
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
