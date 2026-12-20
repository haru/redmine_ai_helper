---
title: E2E Test Execution Model
type: component
sources: [S081]
updated: 2026-12-16
---

# E2E Test Execution Model

How the Playwright suite (feature 105) runs scenarios and proves they used the
LLM. Environment isolation is on [E2E Redmine Isolation](./e2e-redmine-isolation.md);
the command list is in `docs/e2e_testing.md`. Run commands are `npm run e2e`,
`e2e:harness`, `e2e:harness:ruby`, `e2e:lint` from the plugin directory (S081).

## Execution

- **Serial, one project**: `workers: 1`, `fullyParallel: false`, `retries: 0`.
  The model profile selection and Think switch are global `AiHelperSetting`
  values, so two scenarios must never overlap (S081).
- **Order by file name**: `10-openai`, `20-anthropic`, `30-gemini` specs. Project
  `dependencies` were rejected because selecting Anthropic would pull in OpenAI;
  `describe.serial` was rejected because one failure would skip the remaining
  features (S081).
- **Selection** by `E2E_PROVIDER` and `E2E_FEATURE`, validated in
  `e2e/lib/selection.js` while the config is evaluated, before any server or DB
  exists. Env vars are used because Playwright's CLI rejects unknown options
  (S081).
- **Scope**: 17 scenarios (OpenAI 13, Anthropic 2, Gemini 2) (S081).
- **Data** is seeded without the LLM (`seed.rb`); model profiles are created
  through the admin UI in each provider's `beforeAll` (S081).

## Counting LLM calls

The plugin shows a provider error as an ordinary message, so a failed call is
indistinguishable from an answer in the UI. The boot file therefore prepends a
module to `RubyLLM::Provider#complete` that appends `{provider, model, status}`
to `e2e/.run/llm_calls.jsonl` and re-raises errors. Each test asserts (S081):

- no call with `status: error`, none to a model that is neither Base nor Think;
- except #12, at least one Base call and zero Think calls;
- #12 (health report): exactly one Think call.

The Think model is enabled only around #12 and disabled in its teardown, so
other `think_chat` users (#4 reply draft, #13 comparison) get the Base provider
via `think_or_main_provider` (S081). `Provider#complete` is the single chat
entry; embeddings and `compact` are not counted (S081).

## Keeping the existing toolchain unchanged

- Vitest includes only `test/javascript/**/*.test.js`; E2E files are `*.spec.js`.
- `eslint.config.js` ignores `e2e/**`; E2E has its own config.
- Harness tests of pure modules run under their own `e2e/harness.config.js`
  because the scenario config has a `webServer` (S081).
- Timeouts: 7 min per test, 3 min per LLM answer, 5 min for #12 (S081).

See also [Browser-Side JavaScript Tests](./js-test-convention.md).
