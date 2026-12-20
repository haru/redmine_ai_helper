// Feature #5 sub-issues: generate sub-issue proposals, register them and check
// that child issues appear on the issue page.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * Links of the child issues listed on the issue page. The precondition and the
 * final check share this one definition, so they cannot drift apart (FR-004 of
 * specs/106-fix-e2e-sub-issues-precondition).
 */
const CHILD_ISSUE_LINKS = "#issue_tree a.issue";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function subIssues({ userPage, llmCalls }) {
  await userPage.goto("/issues/1");
  // The page is server-rendered; the button proves it is fully shown before
  // the absence check below.
  await expect(userPage.locator(".ai-helper-subissuer-generator-button")).toBeVisible();
  // Child issues are not listed before the generation, so every link below is
  // a result of this scenario. The #issue_tree container itself is not
  // checked: Redmine renders it for users with manage_subtasks even when the
  // issue has no child issues (app/views/issues/show.html.erb).
  await expect(userPage.locator(CHILD_ISSUE_LINKS)).toHaveCount(0);
  await userPage.locator(".ai-helper-subissuer-generator-button").click();
  const index = userPage.locator("#ai-helper-subissues-index");
  await index.locator("#ai_helper_subissues_instructions").fill("Split into two small tasks.");
  await index.getByRole("button", { name: "Generate draft" }).click();
  const table = userPage.locator("#ai-helper-generated-subissues table.ai-helper-sub-issues-table");
  await expect(table).toBeVisible({ timeout: LLM_TIMEOUT });
  await expect(table.locator("tbody tr").first()).toBeVisible();
  const proposedCount = await table.locator("tbody tr").count();
  await table.locator("xpath=ancestor::form").locator("input[type=submit]").click();
  await expect(userPage.locator("#issue_tree")).toBeVisible();
  // Every proposed row is registered as one child issue.
  await expect(userPage.locator(CHILD_ISSUE_LINKS)).toHaveCount(proposedCount);
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
