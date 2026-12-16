// Feature #1 chat: ask one short question in the project's chat sidebar and
// wait for the streamed answer.
import { expectNoAiHelperError, expectCalls } from "./common.js";
import { sendChatMessage } from "./chat_helpers.js";

/**
 * @param {{userPage: import("@playwright/test").Page, llmCalls: object}} fixtures - test fixtures
 */
export default async function chat({ userPage, llmCalls }) {
  await sendChatMessage(userPage, "Reply with the single word OK.");
  await expectNoAiHelperError(userPage);
  expectCalls(llmCalls, { think: 0 });
}
