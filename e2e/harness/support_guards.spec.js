// The guards of e2e/support/* that raise before any browser or server is used.
import { test, expect } from "@playwright/test";
import { createModelProfile, setThinkModel } from "../support/admin.js";
import { openLoggedInPage, loadSelection, parseSelection } from "../support/fixtures.js";
import { expectCalls } from "../support/scenarios/common.js";
import { SCENARIOS } from "../support/scenarios/index.js";
import { FEATURES } from "../lib/selection.js";

test.describe("support guards", () => {
  test("createModelProfile rejects an unknown provider", async () => {
    await expect(createModelProfile(null, { provider: "mistral", name: "n", key: "k", model: "m" })).rejects.toThrow(/unknown provider "mistral"/);
  });

  test("setThinkModel rejects a value that is not a boolean", async () => {
    await expect(setThinkModel(null, "yes")).rejects.toThrow(/expects a boolean, got string/);
  });

  test("openLoggedInPage rejects an unknown login", async () => {
    await expect(openLoggedInPage(null, {}, "someone")).rejects.toThrow(/unknown E2E login "someone"/);
  });

  test("expectCalls rejects a think count other than 0 or 1", () => {
    expect(() => expectCalls({ counts: () => ({}) }, { think: 2 })).toThrow(/think must be 0 or 1, got 2/);
  });

  test("loadSelection needs E2E_SELECTION", () => {
    const saved = process.env.E2E_SELECTION;
    delete process.env.E2E_SELECTION;
    try {
      expect(() => loadSelection()).toThrow(/E2E_SELECTION is not set/);
    } finally {
      if (saved !== undefined) {
        process.env.E2E_SELECTION = saved;
      }
    }
  });

  test("parseSelection rejects text that is not JSON or has the wrong shape", () => {
    expect(() => parseSelection("{oops")).toThrow(/not valid JSON/);
    expect(() => parseSelection("[]")).toThrow(/must be an object/);
    expect(() => parseSelection('{"scenarios":[],"skipped":{},"providers":{}}')).toThrow(/must be an object/);
    expect(() => parseSelection('{"scenarios":[],"skipped":[],"providers":[]}')).toThrow(/must be an object/);
    expect(parseSelection('{"scenarios":[],"skipped":[],"providers":{}}')).toEqual({ scenarios: [], skipped: [], providers: {} });
  });

  test("every catalog feature has exactly one scenario function", () => {
    expect(Object.keys(SCENARIOS).sort()).toEqual(FEATURES.map((feature) => feature.id).sort());
    for (const run of Object.values(SCENARIOS)) {
      expect(typeof run).toBe("function");
    }
  });
});
