// Provider environment, feature catalog and selection rules of the E2E runner
// (contracts/e2e-runner.md "Selection rules", data-model.md). Pure module: it
// reads only the environment object it is given.

/** Provider ids in run order (R-005). */
export const PROVIDER_IDS = Object.freeze(["openai", "anthropic", "gemini"]);

/** Environment variable prefix of each provider (FR-006). */
const ENV_PREFIX = {
  openai: "E2E_OPEN_AI",
  anthropic: "E2E_ANTHROPIC",
  gemini: "E2E_GEMINI",
};

const OPENAI_ONLY = Object.freeze(["openai"]);

/**
 * Feature catalog, numbers and order follow spec FR-011. `think` is true when
 * the scenario switches the Think model on (only #12, R-007).
 */
export const FEATURES = Object.freeze([
  Object.freeze({ number: 1, id: "chat", providers: PROVIDER_IDS, think: false }),
  Object.freeze({ number: 2, id: "custom-command", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 3, id: "issue-summary", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 4, id: "issue-reply", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 5, id: "sub-issues", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 6, id: "assignee-suggestion", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 7, id: "issue-completion", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 8, id: "typo-check", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 9, id: "wiki-summary", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 10, id: "wiki-completion", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 11, id: "stuff-todo", providers: OPENAI_ONLY, think: false }),
  Object.freeze({ number: 12, id: "health-report", providers: PROVIDER_IDS, think: true }),
  Object.freeze({ number: 13, id: "health-report-comparison", providers: OPENAI_ONLY, think: false }),
]);

/** Error raised for every invalid environment or selection. */
export class SelectionError extends Error {
  /**
   * @param {string} message - what is wrong, naming the cause
   */
  constructor(message) {
    super(message);
    this.name = "SelectionError";
  }
}

/**
 * @param {string|undefined} value - raw environment value
 * @returns {string} the trimmed value, "" when unset or whitespace only
 */
function clean(value) {
  return value === undefined ? "" : value.trim();
}

/**
 * Reads a comma-separated list variable. Blank means "not set".
 * @param {Record<string, string|undefined>} env - environment
 * @param {string} name - variable name
 * @returns {string[]|null} trimmed elements, or null when the variable is blank
 */
function listVariable(env, name) {
  const raw = clean(env[name]);
  if (raw === "") {
    return null;
  }
  // An empty element ("a,,b") is not dropped: it reaches the unknown
  // provider / feature check below and is reported there as "".
  return raw.split(",").map((item) => item.trim());
}

/**
 * @param {string} id - provider id
 * @param {Record<string, string|undefined>} env - environment
 * @returns {{id: string, key: string, baseModel: string, thinkModel: string, missing: string[], names: Record<string, string>}} provider configuration (`names` are the variable names, for messages)
 */
function loadProvider(id, env) {
  const prefix = ENV_PREFIX[id];
  const names = { key: `${prefix}_KEY`, baseModel: `${prefix}_BASE_MODEL`, thinkModel: `${prefix}_THINK_MODEL` };
  const values = {
    key: clean(env[names.key]),
    baseModel: clean(env[names.baseModel]),
    thinkModel: clean(env[names.thinkModel]),
  };
  const missing = Object.keys(names).filter((field) => values[field] === "").map((field) => names[field]);
  return { id, ...values, missing, names };
}

/**
 * @param {string[]} requested - provider ids from E2E_PROVIDER
 * @returns {string[]} the ids in run order
 */
function requestedProviders(requested) {
  for (const id of requested) {
    if (!PROVIDER_IDS.includes(id)) {
      throw new SelectionError(`E2E_PROVIDER: unknown provider "${id}"; allowed: ${PROVIDER_IDS.join(", ")}`);
    }
  }
  return PROVIDER_IDS.filter((id) => requested.includes(id));
}

/**
 * @param {string[]} requested - tokens from E2E_FEATURE
 * @returns {object[]} catalog features in catalog order, without duplicates
 */
function requestedFeatures(requested) {
  const found = new Set();
  for (const token of requested) {
    const feature = FEATURES.find((candidate) => String(candidate.number) === token || candidate.id === token);
    if (!feature) {
      const allowed = FEATURES.map((candidate) => `${candidate.number}/${candidate.id}`).join(", ");
      throw new SelectionError(`E2E_FEATURE: unknown feature "${token}"; allowed: ${allowed}`);
    }
    found.add(feature);
  }
  return FEATURES.filter((feature) => found.has(feature));
}

/**
 * @param {string} providerId - provider to list the features of
 * @param {object[]|null} wanted - features from E2E_FEATURE, or null for "all"
 * @returns {object[]} catalog features the provider is a target of, in catalog order
 */
function featuresFor(providerId, wanted) {
  return FEATURES.filter((feature) => feature.providers.includes(providerId) && (!wanted || wanted.includes(feature)));
}

/**
 * @param {object[]} remaining - provider configurations that are not skipped
 * @param {object[]|null} wanted - features from E2E_FEATURE, or null for "all"
 * @returns {{provider: string, feature: object}[]} scenarios in provider then catalog order
 */
function buildScenarios(remaining, wanted) {
  for (const feature of wanted ?? []) {
    if (!remaining.some((provider) => feature.providers.includes(provider.id))) {
      const checked = remaining.map((provider) => provider.id).join(", ");
      throw new SelectionError(
        `Feature #${feature.number} ${feature.id} is not a target of any selected provider (checked: ${checked})`,
      );
    }
  }
  return remaining.flatMap((provider) =>
    featuresFor(provider.id, wanted).map((feature) => ({ provider: provider.id, feature })),
  );
}

/**
 * Evaluates the provider variables and E2E_PROVIDER / E2E_FEATURE.
 * @param {Record<string, string|undefined>} env - environment (process.env)
 * @returns {{scenarios: {provider: string, feature: object}[], skipped: {provider: string, missing: string[], features: object[]}[], providers: Record<string, object>}} the selection
 * @throws {SelectionError} when nothing can run or the selection is invalid
 */
export function selectScenarios(env) {
  const candidateIds = requestedProviders(listVariable(env, "E2E_PROVIDER") ?? PROVIDER_IDS);
  const wanted = listVariable(env, "E2E_FEATURE");
  const wantedFeatures = wanted && requestedFeatures(wanted);

  const candidates = candidateIds.map((id) => loadProvider(id, env));
  const skipped = candidates.filter((provider) => provider.missing.length > 0).map((provider) => ({
    provider: provider.id,
    missing: provider.missing,
    // What the provider would have run, so the report can list it as skipped (FR-007).
    features: featuresFor(provider.id, wantedFeatures),
  }));
  const remaining = candidates.filter((provider) => provider.missing.length === 0);
  if (remaining.length === 0) {
    const detail = skipped.map((entry) => `${entry.provider}: ${entry.missing.join(", ")}`).join("; ");
    throw new SelectionError(`No usable provider. Missing variables per provider: ${detail}`);
  }
  for (const provider of remaining) {
    if (provider.baseModel === provider.thinkModel) {
      throw new SelectionError(
        `${provider.id}: ${provider.names.baseModel} and ${provider.names.thinkModel} must differ ` +
          "(calls are told apart by model name)",
      );
    }
  }

  const scenarios = buildScenarios(remaining, wantedFeatures);
  const providers = Object.fromEntries(remaining.map(({ id, key, baseModel, thinkModel }) => [
    id, { id, key, baseModel, thinkModel },
  ]));
  return { scenarios, skipped, providers };
}

/**
 * @param {{provider: string, feature: {number: number, id: string}}} scenario - one selected scenario
 * @returns {string} test title "<provider> › #<n> <feature id>" (FR-018)
 */
export function scenarioTitle(scenario) {
  return `${scenario.provider} › #${scenario.feature.number} ${scenario.feature.id}`;
}
