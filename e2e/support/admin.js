// Admin UI helpers: model profiles and the AI Helper model settings (FR-009).
// Everything goes through the real admin pages; nothing is seeded.
import { expect } from "@playwright/test";

/** Provider id -> value of the model profile form's "LLM type" select. */
const LLM_TYPES = { openai: "OpenAI", anthropic: "Anthropic", gemini: "Gemini" };

/**
 * Creates a model profile through the admin form. The API key is typed into
 * the password field only and never logged (R-009).
 * @param {import("@playwright/test").Page} page - admin page
 * @param {{provider: string, name: string, key: string, model: string}} profile - profile to create
 * @returns {Promise<string>} the profile's option label in the settings selects
 */
export async function createModelProfile(page, { provider, name, key, model }) {
  const llmType = LLM_TYPES[provider];
  if (!llmType) {
    throw new Error(`unknown provider "${provider}"`);
  }
  await page.goto("/ai_helper_model_profiles_new");
  await page.locator("#ai_helper_model_profile_llm_type").selectOption(llmType);
  await page.locator("#ai_helper_model_profile_name").fill(name);
  // The key field is readonly until the first click (autofill prevention in
  // ai_helper_model_profile.js); fill() would wait for it to become editable.
  const keyField = page.locator("#ai_helper_model_profile_access_key");
  await keyField.click();
  await keyField.fill(key);
  await page.locator("#ai_helper_model_profile_llm_model").fill(model);
  await page.locator("#ai-helper-model-profile-form").locator("xpath=ancestor::form").locator("input[type=submit]").click();
  // A rejected form (for example "Name has already been taken") re-renders
  // with #errorExplanation; report it instead of timing out on the flash.
  const flash = page.locator("#flash_notice");
  const errors = page.locator("#errorExplanation");
  await expect(flash.or(errors)).toBeVisible();
  if (await errors.count() > 0) {
    throw new Error(`model profile "${name}" was rejected: ${(await errors.innerText()).trim()}`);
  }
  return `${name} (${llmType}: ${model})`;
}

/**
 * Selects the Base and Think model profiles on the model tab and saves. The
 * Think profile select is hidden until "use Think model" is checked, so the
 * Think model is left switched ON; callers switch it off with setThinkModel.
 * @param {import("@playwright/test").Page} page - admin page
 * @param {{base: string, think: string}} labels - option labels returned by createModelProfile
 */
export async function selectProfiles(page, { base, think }) {
  await page.goto("/ai_helper_settings/index?tab=model");
  await page.locator("#ai_helper_setting_model_profile_id").selectOption({ label: base });
  await page.locator("#ai_helper_setting_use_think_model").check();
  await page.locator("#ai_helper_setting_think_model_profile_id").selectOption({ label: think });
  await saveSettings(page);
}

/**
 * Switches "use Think model" on or off on the model tab and saves.
 * @param {import("@playwright/test").Page} page - admin page
 * @param {boolean} enabled - desired state
 */
export async function setThinkModel(page, enabled) {
  if (typeof enabled !== "boolean") {
    throw new Error(`setThinkModel expects a boolean, got ${typeof enabled}`);
  }
  await page.goto("/ai_helper_settings/index?tab=model");
  await page.locator("#ai_helper_setting_use_think_model").setChecked(enabled);
  await saveSettings(page);
  await page.goto("/ai_helper_settings/index?tab=model");
  await expect(page.locator("#ai_helper_setting_use_think_model")).toBeChecked({ checked: enabled });
}

/**
 * Submits the settings form and waits for the success flash.
 * @param {import("@playwright/test").Page} page - admin page on the settings form
 */
async function saveSettings(page) {
  await page.locator("#ai-helper-settings-index form input[type=submit]").click();
  await expect(page.locator("#flash_notice")).toBeVisible();
}
