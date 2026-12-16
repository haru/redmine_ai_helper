// Feature #11 "what to do today": open the To Do modal from the account menu
// on a project page and wait for the streamed suggestions.
import { expect } from "@playwright/test";
import { LLM_TIMEOUT, expectAnswer, expectNoAiHelperError, expectCalls } from "./common.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function stuffTodo({ userPage, llmCalls }) {
  await userPage.goto("/projects/e2e-project");
  await userPage.locator("#account .dropdown-trigger").click();
  await userPage.locator("#ai-helper-stuff-todo-link").click();
  const body = userPage.locator("#ai-helper-stuff-todo-body");
  await expectAnswer(body);
  // The streaming cursor is removed when the stream has ended.
  await expect(body.locator(".ai-helper-cursor")).toHaveCount(0, { timeout: LLM_TIMEOUT });
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
