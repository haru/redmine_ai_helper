// Feature #7 issue completion: type into the description of a new issue with
// the completion switched on and wait for the inline suggestion.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function issueCompletion({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project/issues/new");
  await userPage.locator("#ai-helper-autocompletion-description-toggle").check();
  await userPage.locator("#issue_description").pressSequentially("The login page shows an error when", { delay: 30 });
  await expect(userPage.locator(".ai-helper-inline-suggestion").first()).toBeVisible({ timeout: LLM_TIMEOUT });
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
