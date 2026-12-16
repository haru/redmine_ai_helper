// One describe block per provider (R-005, FR-007, FR-009, FR-018). A provider
// whose variables are missing gets skipped tests that name them; a selected
// provider creates its Base and Think model profiles in the admin UI once.
import { test, BASE_URL, LOCALE, ADMIN_LOGIN, loadSelection, openLoggedInPage } from "./fixtures.js";
import { createModelProfile, selectProfiles, setThinkModel } from "./admin.js";
import { scenarioTitle } from "../lib/selection.js";
import { SCENARIOS } from "./scenarios/index.js";

/**
 * Registers the tests of one provider.
 * @param {string} providerId - openai | anthropic | gemini
 */
export function defineProviderSuite(providerId) {
  const selection = loadSelection();
  const skipped = selection.skipped.find((entry) => entry.provider === providerId);
  const selected = selection.scenarios.filter((scenario) => scenario.provider === providerId);

  const runnerOf = (feature) => {
    const run = SCENARIOS[feature.id];
    if (typeof run !== "function") {
      throw new Error(`no scenario function for feature #${feature.number} ${feature.id} of ${providerId}`);
    }
    return run;
  };

  // An unnamed group: the report title is then exactly `<provider> › #<n> <feature id>`.
  test.describe(() => {
    test.use({ provider: providerId });

    for (const feature of skipped?.features ?? []) {
      // The list reporter does not print skip reasons, so the missing variable
      // names are also part of the title (FR-007).
      const reason = `missing environment variables: ${skipped.missing.join(", ")}`;
      test(`${scenarioTitle({ provider: providerId, feature })} [skipped: ${reason}]`, () => {
        test.skip(true, reason);
      });
    }

    if (selected.length === 0) {
      return;
    }
    const config = selection.providers[providerId];

    // Playwright starts a new worker after a failed test and runs beforeAll
    // again; profile names are unique in Redmine, so the worker index is part
    // of the name (R-005: a failed scenario must not stop the others).
    test.beforeAll(async ({ browser }, testInfo) => {
      const page = await openLoggedInPage(browser, { baseURL: BASE_URL, locale: LOCALE }, ADMIN_LOGIN);
      try {
        const label = `${providerId.toUpperCase()} w${testInfo.workerIndex}`;
        const base = await createModelProfile(page, { provider: providerId, name: `E2E ${label} Base`, key: config.key, model: config.baseModel });
        const think = await createModelProfile(page, { provider: providerId, name: `E2E ${label} Think`, key: config.key, model: config.thinkModel });
        await selectProfiles(page, { base, think });
        await setThinkModel(page, false);
      } finally {
        await page.context().close();
      }
    });

    for (const scenario of selected) {
      const run = runnerOf(scenario.feature);
      test(scenarioTitle(scenario), async ({ userPage, adminPage, llmCalls }) => {
        await run({ userPage, adminPage, llmCalls });
      });
    }
  });
}
