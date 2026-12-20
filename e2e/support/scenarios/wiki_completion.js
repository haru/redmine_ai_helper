// Feature #10 wiki completion: type into the wiki editor with the completion
// switched on and wait for the inline suggestion.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function wikiCompletion({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project/wiki/E2E_Page/edit");
  await userPage.locator("#ai-helper-autocompletion-wiki-toggle").check();
  const editor = userPage.locator("#content_text");
  await editor.click();
  await editor.press("Control+End");
  // Typed with a short delay per key like a person would: in this editor a
  // burst typed with no delay did not trigger a completion request.
  await editor.pressSequentially("\n\nTo reset a password you first have to", { delay: 30 });
  await expect(userPage.locator(".ai-helper-inline-suggestion").first()).toBeVisible({ timeout: LLM_TIMEOUT });
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
