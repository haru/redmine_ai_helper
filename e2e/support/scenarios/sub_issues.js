// Feature #5 sub-issues: generate sub-issue proposals, register them and check
// that child issues appear on the issue page.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function subIssues({ userPage, llmCalls }) {
  await userPage.goto("/issues/1");
  // No child issues before the generation, so the tree below is the result.
  await expect(userPage.locator("#issue_tree")).toHaveCount(0);
  await userPage.locator(".ai-helper-subissuer-generator-button").click();
  const index = userPage.locator("#ai-helper-subissues-index");
  await index.locator("#ai_helper_subissues_instructions").fill("Split into two small tasks.");
  await index.getByRole("button", { name: "Generate draft" }).click();
  const table = userPage.locator("#ai-helper-generated-subissues table.ai-helper-sub-issues-table");
  await expect(table).toBeVisible({ timeout: LLM_TIMEOUT });
  await expect(table.locator("tbody tr").first()).toBeVisible();
  await table.locator("xpath=ancestor::form").locator("input[type=submit]").click();
  await expect(userPage.locator("#issue_tree")).toBeVisible();
  await expect(userPage.locator("#issue_tree a.issue").first()).toBeVisible();
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
