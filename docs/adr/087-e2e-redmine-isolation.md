# ADR-087: Isolate the Playwright E2E Redmine from the developer's Redmine

**Date**: 2026-12-16
**Status**: Accepted

## Context

The E2E suite under `e2e/` drives a real Redmine on port 4000 against real
OpenAI, Anthropic and Gemini APIs. The developer's own Redmine (port 3000)
runs from the same Redmine root and shares its database, schema dump, log,
secret and attachment directories. A test run must not read from or write to
any of them, must not need files added to the Redmine root, and must be able
to count the LLM calls it makes (the Think model may be called once per
provider).

## Decision

1. **Environment**: the E2E Redmine runs in the `development` environment
   (CSRF protection and live assets as on port 3000). A boot file,
   `e2e/server/e2e_boot.rb`, is the only place that configures it.
2. **Locations moved before `Rails.application.initialize!`** into the
   git-ignored `e2e/.run/`, which is deleted and recreated at every run:
   database (`ENV["DB_NAME"]`), schema dump (`ENV["SCHEMA"]`, because
   `redmine:plugins:migrate` dumps the schema unconditionally), Rails log
   (`config.logger`), secret (in-memory `secret_key_base`) and attachment and
   thumbnail directories (`Attachment.storage_path=`). The boot file raises if
   the resolved database path is not under `e2e/.run/`.
3. **Database preparation** runs in-process (`e2e/server/prepare_db.rb`) so the
   migration output goes to the E2E log, not to `log/development.log`.
   `e2e/server/seed.rb` creates the data without any LLM call.
4. **Server lifecycle**: Playwright's `webServer` starts `e2e/server/start.sh`,
   which exits at once when port 4000 is taken and otherwise `exec`s puma on
   `127.0.0.1:4000`. Playwright stops it at the end of the run, on failure and
   on Ctrl+C.
5. **LLM call recording**: the boot file prepends a module to
   `RubyLLM::Provider#complete` that appends `{provider, model, status}` to
   `e2e/.run/llm_calls.jsonl` when the call ends (`status` is `ok` when the
   call returned and `error` when it raised; the error is not rescued). No
   message content, header or key is recorded. The fixtures read the file to
   assert the Base and Think call counts of every scenario.
6. **Keys**: kept out of run artifacts by a password field (screenshots show it
   masked), `trace` and `video` off, `:access_key` added to the E2E
   `filter_parameters`, and a scan of `e2e/.run/`, `e2e/test-results/` and
   `e2e/playwright-report/` for every `E2E_*_KEY` value by `globalTeardown` and
   by a last reporter (the HTML and JSON reports are written after
   `globalTeardown`). `e2e/.run/db/` is excluded: the plugin stores the model
   profiles' keys in the E2E database by design.

## Consequences

- No Redmine core file in the Redmine root is created or edited (the plugin still reads `config/ai_helper/config.yml`: a `logger:` section writes the plugin log under the root's `log/`, and Langfuse settings send real traces), and the port-3000 server
  and its database are untouched. Verified by comparing checksums of
  `db/redmine.sqlite3*`, `db/schema.rb` and `log/development.log` before and
  after a run.
- `Provider#complete` is the single entry for chat requests (synchronous and
  streaming, every tool-loop round). The recorder does **not** see other
  RubyLLM paths: embeddings (`RubyLLM::Provider#embed`, used by the vector
  search, which E2E does not cover) and `Provider#compact`. Both are outside
  the E2E scope; if a scenario ever uses them, the counters will not include
  them.
- The recorder is a monkey patch that exists only in the E2E process. A RubyLLM
  upgrade that renames `complete` or its `model:` keyword breaks the E2E suite
  (a renamed `model:` keyword raises from `options.fetch(:model)`; a renamed `complete` is no longer called, so the suite fails through the "at least one Base call" assertion), not the plugin.
- The HTML report stores its data zipped, so a byte scan of it cannot find a
  key inside. The JSON report written next to it carries the same titles,
  errors and attachment names in plain text and is scanned instead.
- Langfuse, Qdrant and MCP configuration are read from the Redmine root
  (`config/ai_helper/`) and are not isolated; they are out of scope for the E2E
  suite.

## Alternatives Considered

- **A `config/environments/e2e.rb` and a `database.yml` entry**: needs files in
  the Redmine root, outside the plugin.
- **`config/additional_environment.rb`**: also read by the port-3000 server.
- **The `test` environment**: disables forgery protection and session
  verification, which would hide real browser failures.
- **The `production` environment**: needs precompiled assets; `assets:precompile`
  writes `public/assets/`, which the port-3000 server would then serve.
- **Counting calls from the Rails log**: the plugin does not log the model id
  per request and RubyLLM's debug logging prints request bodies.
