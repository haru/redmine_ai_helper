// Feature #12 health report generation: the only scenario that switches the
// Think model on (R-007, FR-015). The admin enables it, the E2E user generates
// the report, and the admin disables it again even when the scenario fails.
import { expect } from "@playwright/test";
import { THINK_LLM_TIMEOUT, expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";
import { setThinkModel } from "../admin.js";

/** Partial listing the saved reports of the project, one `tr.ai-helper-report-row` each. */
const HISTORY_URL = "/projects/e2e-project/ai_helper/health_reports";

/**
 * @param {{userPage: import("@playwright/test").Page, adminPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function healthReport({ userPage, adminPage, llmCalls }) {
  await setThinkModel(adminPage, true);
  let failure = null;
  try {
    // The project page keeps showing the previous (seeded) report's header
    // after a generation, so completion is read from the saved reports instead:
    // the history, opened in a second page, gains exactly one row.
    const history = await userPage.context().newPage();
    const rows = history.locator("tr.ai-helper-report-row");
    await history.goto(HISTORY_URL);
    const before = await rows.count();

    await userPage.goto("/projects/e2e-project");
    await userPage.locator("#ai-helper-generate-project-health-link").click();
    await expect.poll(async () => {
      await history.goto(HISTORY_URL);
      return rows.count();
    }, { timeout: THINK_LLM_TIMEOUT, intervals: [5000] }).toBe(before + 1);
    await history.close();

    await expectAnswer(userPage.locator("#ai-helper-project-health-result"), { timeout: THINK_LLM_TIMEOUT });
    await expectNoAiHelperError(userPage);
    expectCalls(llmCalls, { think: 1 });
  } catch (error) {
    failure = error;
  }
  // The Think model is switched off again even when the scenario failed; both
  // errors are kept when the cleanup fails too (CRF-110).
  let cleanupFailure = null;
  try {
    await setThinkModel(adminPage, false);
  } catch (error) {
    cleanupFailure = error;
  }
  if (failure && cleanupFailure) {
    throw new AggregateError([failure, cleanupFailure], "health report failed and the Think model could not be switched off");
  }
  if (failure || cleanupFailure) {
    throw failure ?? cleanupFailure;
  }
}
