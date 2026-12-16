// Support test (no provider, no LLM call): creating model profiles and saving
// the model settings through the admin UI does not call any LLM (FR-009, FR-017).
import { test, expect } from "../support/fixtures.js";
import { createModelProfile, selectProfiles, setThinkModel } from "../support/admin.js";

test.skip(() => Boolean(process.env.E2E_FEATURE?.trim()), "support tests are skipped when E2E_FEATURE is set");

test("UI-only: model profile creation and settings save make no LLM call", async ({ adminPage, llmCalls }) => {
  // A fixed dummy key: this test must never need a real one.
  const base = await createModelProfile(adminPage, { provider: "openai", name: "E2E UI check Base", key: "dummy-key-not-used", model: "e2e-ui-base" });
  const think = await createModelProfile(adminPage, { provider: "openai", name: "E2E UI check Think", key: "dummy-key-not-used", model: "e2e-ui-think" });
  await selectProfiles(adminPage, { base, think });
  await setThinkModel(adminPage, true);
  await setThinkModel(adminPage, false);
  await expect(adminPage.locator("#ai_helper_setting_model_profile_id option:checked")).toHaveText(base);
  expect(llmCalls.all()).toEqual([]);
});
