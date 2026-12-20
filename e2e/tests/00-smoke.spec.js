// Support test (no provider, no LLM call): both users can log in and the E2E
// user sees the AI Helper project menu. Run it directly with dummy values for
// the OpenAI variables to check the harness without any API cost:
//   npx playwright test -c e2e/playwright.config.js e2e/tests/00-smoke.spec.js
import { test, expect } from "../support/fixtures.js";

test.skip(() => Boolean(process.env.E2E_FEATURE?.trim()), "support tests are skipped when E2E_FEATURE is set");

test("smoke: admin and E2E user can log in; the user sees the AI Helper menu", async ({ adminPage, userPage, llmCalls }) => {
  await expect(adminPage.locator("#account .user-login")).toHaveText("@admin");
  await userPage.goto("/projects/e2e-project");
  await expect(userPage.locator("#account .user-login")).toHaveText("@e2e-user");
  await expect(userPage.locator("#main-menu")).toContainText("AI Helper");
  expect(llmCalls.all()).toEqual([]);
});
