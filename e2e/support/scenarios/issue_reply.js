// Feature #4 issue reply: generate a comment draft from short instructions on
// the issue edit page. The Think model stays switched off (R-007).
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function issueReply({ userPage, llmCalls }) {
  await userPage.goto("/issues/1/edit");
  await userPage.locator("#ai-helper-reply-fields legend").click();
  const instructions = userPage.locator("#ai-helper-reply-instructions");
  await expect(instructions).toBeVisible();
  await instructions.fill("Say thanks and ask for the browser version.");
  await userPage.locator("#ai-helper-generate-reply-btn").click();
  // The streaming element has text from the first chunk; the apply button is
  // added when the stream is complete, and the call is recorded only then.
  await expect(userPage.locator("#ai-helper-generate_reply-area .ai-helper-reply-apply-btn")).toBeVisible({ timeout: LLM_TIMEOUT });
  await expectAnswer(userPage.locator("#ai-helper-streaming-reply"));
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
