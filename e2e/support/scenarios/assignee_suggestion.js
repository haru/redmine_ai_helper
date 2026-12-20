// Feature #6 assignee suggestion: the instruction-based path only (vector
// search / Qdrant is out of scope, spec Assumptions). The seeded project
// setting tells the model to assign login page issues to "E2E User".
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function assigneeSuggestion({ userPage, llmCalls }) {
  await userPage.goto("/issues/1/edit");
  await userPage.locator("a.ai-helper-suggest-assignee-link").click();
  // The workload category is rendered without an LLM call; the instruction
  // category is the one that comes from the model, and a response that cannot
  // be parsed leaves it empty ("no suggestions") without raising.
  const instruction = userPage.locator(".ai-helper-suggest-assignee-category-instruction");
  await expect(instruction).toBeVisible({ timeout: LLM_TIMEOUT });
  await expect(instruction.locator(".ai-helper-suggest-assignee-list li").first()).toBeVisible();
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
