import { test, expect } from "@playwright/test";
import { selectScenarios, PROVIDER_IDS, FEATURES, scenarioTitle } from "../lib/selection.js";

const ALL_ENV = {
  E2E_OPEN_AI_KEY: "sk-openai",
  E2E_OPEN_AI_BASE_MODEL: "openai-base",
  E2E_OPEN_AI_THINK_MODEL: "openai-think",
  E2E_ANTHROPIC_KEY: "sk-anthropic",
  E2E_ANTHROPIC_BASE_MODEL: "anthropic-base",
  E2E_ANTHROPIC_THINK_MODEL: "anthropic-think",
  E2E_GEMINI_KEY: "sk-gemini",
  E2E_GEMINI_BASE_MODEL: "gemini-base",
  E2E_GEMINI_THINK_MODEL: "gemini-think",
};

/**
 * @param {Record<string, string|undefined>} overrides - values layered over ALL_ENV (undefined removes a key)
 * @returns {Record<string, string>} environment for selectScenarios
 */
function envWith(overrides = {}) {
  const env = { ...ALL_ENV, ...overrides };
  for (const [name, value] of Object.entries(env)) {
    if (value === undefined) {
      delete env[name];
    }
  }
  return env;
}

/**
 * @param {{scenarios: {provider: string, feature: {number: number}}[]}} result - selection result
 * @returns {string[]} "provider:number" pairs
 */
function pairs(result) {
  return result.scenarios.map((scenario) => `${scenario.provider}:${scenario.feature.number}`);
}

test.describe("catalog", () => {
  test("provider order is OpenAI, Anthropic, Gemini", () => {
    expect(PROVIDER_IDS).toEqual(["openai", "anthropic", "gemini"]);
  });

  test("features are numbered 1..13 in order with unique ids", () => {
    expect(FEATURES.map((feature) => feature.number)).toEqual([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]);
    expect(new Set(FEATURES.map((feature) => feature.id)).size).toBe(13);
  });

  test("only #12 switches the Think model on", () => {
    expect(FEATURES.filter((feature) => feature.think).map((feature) => feature.number)).toEqual([12]);
  });
});

test.describe("default selection", () => {
  test("all keys: OpenAI 13 scenarios, Anthropic and Gemini #1 and #12, in provider then catalog order", () => {
    const result = selectScenarios(envWith());
    const expected = [
      ...Array.from({ length: 13 }, (_, index) => `openai:${index + 1}`),
      "anthropic:1", "anthropic:12", "gemini:1", "gemini:12",
    ];
    expect(pairs(result)).toEqual(expected);
    expect(result.skipped).toEqual([]);
  });

  test("returns the provider configuration of every selected provider", () => {
    const result = selectScenarios(envWith());
    expect(result.providers.anthropic).toEqual({
      id: "anthropic", key: "sk-anthropic", baseModel: "anthropic-base", thinkModel: "anthropic-think",
    });
  });

  test("scenario titles read '<provider> › #<n> <feature id>'", () => {
    const result = selectScenarios(envWith());
    expect(scenarioTitle(result.scenarios[3])).toBe("openai › #4 issue-reply");
  });
});

test.describe("missing variables", () => {
  test("an unset variable skips the provider and names the variable", () => {
    const result = selectScenarios(envWith({ E2E_GEMINI_KEY: undefined }));
    expect(result.skipped.map(({ provider, missing }) => ({ provider, missing })))
      .toEqual([{ provider: "gemini", missing: ["E2E_GEMINI_KEY"] }]);
    expect(pairs(result).some((pair) => pair.startsWith("gemini"))).toBe(false);
    expect(pairs(result)).toContain("anthropic:12");
  });

  test("a whitespace-only variable counts as missing", () => {
    const result = selectScenarios(envWith({ E2E_ANTHROPIC_BASE_MODEL: "  \t" }));
    expect(result.skipped.map(({ provider, missing }) => ({ provider, missing })))
      .toEqual([{ provider: "anthropic", missing: ["E2E_ANTHROPIC_BASE_MODEL"] }]);
  });

  test("every missing variable of a skipped provider is listed", () => {
    const result = selectScenarios(envWith({ E2E_GEMINI_KEY: "", E2E_GEMINI_THINK_MODEL: undefined }));
    expect(result.skipped[0].missing).toEqual(["E2E_GEMINI_KEY", "E2E_GEMINI_THINK_MODEL"]);
  });

  test("all providers skipped is an error listing each provider with its missing variables", () => {
    expect(() => selectScenarios({})).toThrow(/openai.*E2E_OPEN_AI_KEY.*anthropic.*E2E_ANTHROPIC_KEY.*gemini.*E2E_GEMINI_KEY/s);
  });

  test("only the requested providers are checked for missing variables", () => {
    const result = selectScenarios({ ...envWith({ E2E_GEMINI_KEY: undefined }), E2E_PROVIDER: "openai" });
    expect(result.skipped).toEqual([]);
    expect(result.scenarios.every((scenario) => scenario.provider === "openai")).toBe(true);
  });

  test("a requested provider with missing variables is the only candidate: error", () => {
    expect(() => selectScenarios({ ...envWith({ E2E_GEMINI_KEY: undefined }), E2E_PROVIDER: "gemini" }))
      .toThrow(/gemini.*E2E_GEMINI_KEY/s);
  });
});

test.describe("skipped provider features", () => {
  test("lists the catalog features the skipped provider would have run", () => {
    const result = selectScenarios(envWith({ E2E_GEMINI_KEY: undefined }));
    expect(result.skipped[0].features.map((feature) => feature.number)).toEqual([1, 12]);
  });

  test("intersects them with E2E_FEATURE", () => {
    const result = selectScenarios({ ...envWith({ E2E_GEMINI_KEY: undefined }), E2E_FEATURE: "12,3" });
    expect(result.skipped[0].features.map((feature) => feature.number)).toEqual([12]);
  });

  test("an empty list when none of the selected features belongs to the skipped provider", () => {
    const result = selectScenarios({ ...envWith({ E2E_GEMINI_KEY: undefined }), E2E_FEATURE: "3" });
    expect(result.skipped[0].features).toEqual([]);
  });
});

test.describe("E2E_PROVIDER", () => {
  test("selects a comma-separated subset in catalog order, ignoring spaces", () => {
    const result = selectScenarios({ ...envWith(), E2E_PROVIDER: " gemini , openai", E2E_FEATURE: "1" });
    expect(pairs(result)).toEqual(["openai:1", "gemini:1"]);
  });

  test("a blank value means all providers", () => {
    const result = selectScenarios({ ...envWith(), E2E_PROVIDER: "  ", E2E_FEATURE: "12" });
    expect(pairs(result)).toEqual(["openai:12", "anthropic:12", "gemini:12"]);
  });

  test("an unknown provider is an error naming the value and the allowed ids", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_PROVIDER: "openai,mistral" }))
      .toThrow(/mistral.*openai, anthropic, gemini/s);
  });

  test("an empty list element is an error", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_PROVIDER: "openai," })).toThrow(/E2E_PROVIDER: unknown provider ""/);
  });
});

test.describe("E2E_FEATURE", () => {
  test("selects by number and by id, deduplicated, in catalog order", () => {
    const result = selectScenarios({ ...envWith(), E2E_PROVIDER: "openai", E2E_FEATURE: "typo-check,4,8" });
    expect(pairs(result)).toEqual(["openai:4", "openai:8"]);
  });

  test("a feature only: every provider that has it", () => {
    const result = selectScenarios({ ...envWith(), E2E_FEATURE: "12" });
    expect(pairs(result)).toEqual(["openai:12", "anthropic:12", "gemini:12"]);
  });

  test("a feature that only OpenAI has skips the other providers without error", () => {
    const result = selectScenarios({ ...envWith(), E2E_FEATURE: "3" });
    expect(pairs(result)).toEqual(["openai:3"]);
  });

  test("an unknown feature is an error naming the value and the allowed numbers and ids", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_FEATURE: "14" })).toThrow(/"14".*1\/chat.*13\/health-report-comparison/s);
    expect(() => selectScenarios({ ...envWith(), E2E_FEATURE: "nope" })).toThrow(/nope/);
  });

  test("an empty list element is an error", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_FEATURE: "1,,2" })).toThrow(/E2E_FEATURE: unknown feature ""/);
  });

  test("a feature that no remaining provider has is an error naming the feature and the providers checked", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_PROVIDER: "anthropic", E2E_FEATURE: "3" }))
      .toThrow(/issue-summary.*anthropic/s);
  });

  test("a feature that only a skipped provider has is an error", () => {
    expect(() => selectScenarios({ ...envWith({ E2E_OPEN_AI_KEY: undefined }), E2E_FEATURE: "3" }))
      .toThrow(/issue-summary.*anthropic, gemini/s);
  });

  test("with several features, each must be a target of some remaining provider", () => {
    expect(() => selectScenarios({ ...envWith(), E2E_PROVIDER: "anthropic", E2E_FEATURE: "1,3" }))
      .toThrow(/issue-summary/);
  });
});

test.describe("Base and Think model names", () => {
  test("equal names on a selected provider is an error naming the provider and both variables", () => {
    expect(() => selectScenarios(envWith({ E2E_OPEN_AI_THINK_MODEL: "openai-base" })))
      .toThrow(/openai.*E2E_OPEN_AI_BASE_MODEL.*E2E_OPEN_AI_THINK_MODEL/s);
  });

  test("names differing only in surrounding whitespace are equal", () => {
    expect(() => selectScenarios(envWith({ E2E_OPEN_AI_THINK_MODEL: " openai-base " }))).toThrow(/E2E_OPEN_AI_THINK_MODEL/);
  });

  test("a provider that is not selected is not checked", () => {
    const result = selectScenarios({ ...envWith({ E2E_GEMINI_THINK_MODEL: "gemini-base" }), E2E_PROVIDER: "openai" });
    expect(result.scenarios.length).toBe(13);
  });
});

test.describe("catalog immutability", () => {
  test("the provider list, the catalog and its entries are frozen", () => {
    expect(Object.isFrozen(PROVIDER_IDS)).toBe(true);
    expect(Object.isFrozen(FEATURES)).toBe(true);
    for (const feature of FEATURES) {
      expect(Object.isFrozen(feature)).toBe(true);
      expect(Object.isFrozen(feature.providers)).toBe(true);
    }
  });
});
