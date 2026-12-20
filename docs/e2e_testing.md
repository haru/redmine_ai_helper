# End-to-End Tests (Playwright)

A local-only Playwright suite under `e2e/` drives a separate Redmine on port
4000 against the real OpenAI, Anthropic and Gemini APIs. It is **not** part of
`npm test`, `npm run lint`, the Ruby test suite or
`.devcontainer/regression-check.sh`, and it costs real API calls. Design: ADR-087
([isolation](./adr/087-e2e-redmine-isolation.md)).

## Requirements

- The devcontainer of this repository (`/usr/bin/chromium`, Node.js >= 22).
- `npm ci` once in `plugins/redmine_ai_helper/`.
- The Redmine bundle installed (as for the Ruby tests).
- The environment variables of at least one provider.

## Environment variables

Set them in `.devcontainer/.env` (see `.devcontainer/.env.example`) or export them in the shell.

| Variable | Meaning |
|---|---|
| `E2E_OPEN_AI_KEY`, `E2E_OPEN_AI_BASE_MODEL`, `E2E_OPEN_AI_THINK_MODEL` | OpenAI |
| `E2E_ANTHROPIC_KEY`, `E2E_ANTHROPIC_BASE_MODEL`, `E2E_ANTHROPIC_THINK_MODEL` | Anthropic |
| `E2E_GEMINI_KEY`, `E2E_GEMINI_BASE_MODEL`, `E2E_GEMINI_THINK_MODEL` | Gemini |
| `E2E_PROVIDER` | optional, comma list of `openai`, `anthropic`, `gemini` |
| `E2E_FEATURE` | optional, comma list of feature numbers (`1`-`13`) or ids |

A variable that is unset or only whitespace counts as missing. The Base and
Think model names of a provider must differ: calls are told apart by model
name.

A provider with a missing variable is **skipped**; its tests are listed as
skipped with the variable names in the title. The run fails before the server
starts when no provider is usable, when `E2E_PROVIDER` or `E2E_FEATURE` names
something unknown, when a selected feature belongs to none of the selected
providers, or when Base and Think models are equal.

## Commands

Run in `plugins/redmine_ai_helper/`:

```bash
npm run e2e                      # harness tests, then every selected scenario
E2E_PROVIDER=anthropic npm run e2e
E2E_PROVIDER=openai E2E_FEATURE=4,typo-check npm run e2e
npm run e2e:harness              # unit tests of e2e/lib/*: no server, no LLM
npm run e2e:harness:ruby         # Ruby test of the call recorder (shares a fixture with the JS tests)
npm run e2e:lint                 # ESLint over e2e/ (npm run lint ignores e2e/)
```

## Features

| # | id | OpenAI | Anthropic / Gemini | Think model |
|---|---|---|---|---|
| 1 | `chat` | yes | yes | off |
| 2 | `custom-command` | yes | | off |
| 3 | `issue-summary` | yes | | off |
| 4 | `issue-reply` | yes | | off |
| 5 | `sub-issues` | yes | | off |
| 6 | `assignee-suggestion` | yes | | off |
| 7 | `issue-completion` | yes | | off |
| 8 | `typo-check` | yes | | off |
| 9 | `wiki-summary` | yes | | off |
| 10 | `wiki-completion` | yes | | off |
| 11 | `stuff-todo` | yes | | off |
| 12 | `health-report` | yes | yes | **on** |
| 13 | `health-report-comparison` | yes | | off |

Test titles read `<provider> › #<n> <feature id>`.

## What a run does

1. `e2e/playwright.config.js` validates the variables and the selection, then
   Playwright starts `e2e/server/start.sh`: it fails at once when port 4000 is
   taken, deletes and recreates `e2e/.run/`, creates and migrates a SQLite
   database there, seeds it (no LLM call) and starts puma on `127.0.0.1:4000`.
2. Each selected provider creates its Base and Think model profiles in the admin
   UI, with the Think model switched off.
3. Scenarios run one at a time (the model settings are global), in the order
   OpenAI, Anthropic, Gemini and in catalog order, with no retry. Each scenario
   asserts that a result is shown and no AI Helper error element is present, and
   counts the LLM calls recorded in `e2e/.run/llm_calls.jsonl`: at least one
   successful Base call, no Think call, no failed call and no call to a model
   that is neither Base nor Think (or to another provider). Only #12 enables the
   Think model (and always switches it off again) and asserts exactly one Think
   call. Answer text is never compared with an expected string.
4. The server is stopped at the end, on failure and on Ctrl+C.
5. The run fails when an `E2E_*_KEY` value is found in `e2e/.run/`,
   `e2e/test-results/` or `e2e/playwright-report/`, except in `e2e/.run/db/`:
   the plugin stores the model profiles' keys in the E2E database by design, and
   that directory is git-ignored and recreated at every run.

Two support tests run once per run and make no LLM call: `00-smoke` (login) and
`05-no-llm` (model profile creation and settings save). They are skipped when
`E2E_FEATURE` is set.

## Cost rules

- While developing a scenario, run only that one:
  `E2E_PROVIDER=openai E2E_FEATURE=<n> npm run e2e`.
- Inputs are short fixed English strings and each scenario triggers its action
  once.
- The Think model is called by #12 only, once per provider.
- Never run the whole suite while developing.

## Isolation

The E2E Redmine runs from the same Redmine root as the developer's Redmine but
writes no Redmine core file outside `e2e/.run/`: database, schema dump, Redmine
log, secret, attachments and thumbnails are moved there before the application
initializes. `config/ai_helper/config.yml` (Langfuse, plugin logger) and
`config/ai_helper/config.json` (MCP) are still read from the Redmine root, so
this holds only while `config.yml` has no `logger:` section (otherwise the
plugin log is written under the Redmine root's `log/`) and no Langfuse
settings (otherwise real traces are sent). Langfuse, Qdrant (vector search)
and MCP are not covered by the suite.

## Known limits

- `Provider#complete` is the single entry the call recorder sees. Embeddings and
  context compaction go through other RubyLLM methods and are not counted.
- A key that is also a very short string can match unrelated bytes in the scan
  (for example a PNG); real API keys do not.
- Typing into the completion editors uses a short delay per key: a burst typed
  without delay did not trigger a completion request in the wiki editor.
