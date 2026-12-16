// Feature #2 custom command: send `/<seeded command name> <input>` in the chat
// (the project-scoped command "e2e-echo" is created by e2e/server/seed.rb).
import { expect } from "@playwright/test";
import { expectNoAiHelperError, expectCalls } from "./common.js";
import { sendChatMessage } from "./chat_helpers.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function customCommand({ userPage, llmCalls }) {
  await sendChatMessage(userPage, "/e2e-echo the word OK", async () => {
    // Typing `/` asks the server for the commands of the project; seeing the
    // seeded one proves the command lookup, which plain chat does not use.
    await expect(userPage.locator(".ai-helper-command-suggestions .suggestion-command-name")).toHaveText("/e2e-echo");
  });
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
