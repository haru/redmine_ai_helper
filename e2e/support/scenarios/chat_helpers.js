// Locators and steps of the chat sidebar shared by the chat scenarios.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, ERROR_TEXT, expectAnswer } from "./common.js";

/**
 * Assistant messages are rendered after the stream ends; the streaming
 * placeholder (#aihelper_last_message) has an id and is excluded.
 * @param {import("@playwright/test").Page} page - page with the chat sidebar
 * @returns {import("@playwright/test").Locator} the newest assistant message
 */
export function lastAssistantMessage(page) {
  return page.locator("#aihelper-chat-conversation .aihelper-message > div:not(.aihelper-message-user):not([id])").last();
}

/**
 * Sends one message in the project's chat sidebar and waits for the answer.
 * @param {import("@playwright/test").Page} page - page of the E2E user
 * @param {string} text - message to send
 * @param {(input: import("@playwright/test").Locator) => Promise<void>} [beforeSubmit] - extra step after typing, with the message input
 * @returns {Promise<void>} resolves when the answer is shown
 */
export async function sendChatMessage(page, text, beforeSubmit = async () => {}) {
  await page.goto("/projects/e2e-project");
  const input = page.locator("#ai-helper-message-input");
  await expect(input).toBeVisible();
  await input.fill(text);
  await beforeSubmit(input);
  await page.locator("#aihelper-chat-submit").click();
  // A failed request leaves its error text in the streaming placeholder, which
  // lastAssistantMessage excludes; watch it so a failure shows in seconds
  // instead of as a timeout.
  const failure = page.locator("#aihelper_last_message").filter({ hasText: ERROR_TEXT });
  await expect(lastAssistantMessage(page).or(failure)).toBeVisible({ timeout: LLM_TIMEOUT });
  await expect(failure, "chat error text").toHaveCount(0);
  await expectAnswer(lastAssistantMessage(page));
}
