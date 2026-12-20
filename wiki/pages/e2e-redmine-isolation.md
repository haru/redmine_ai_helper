---
title: E2E Redmine Isolation
type: decision
sources: [S081, S083]
updated: 2026-12-20
---

# E2E Redmine Isolation

ADR-087 (feature 105): the Playwright E2E suite under `e2e/` drives a separate
Redmine on port 4000 against real OpenAI, Anthropic and Gemini APIs. It must
not touch the developer's Redmine on port 3000, which shares the same Redmine
root (S081). Scenario order, selection and call counting are on
[E2E Test Execution Model](./e2e-test-execution-model.md).

## Decision

- **Environment**: `development`, so CSRF protection and live assets behave
  as on port 3000. `test` was rejected because it disables forgery protection
  and session verification, hiding real browser failures; `production` because
  `assets:precompile` writes `public/assets/`, which the port-3000 server
  would then serve (S081).
- **One boot file**, `e2e/server/e2e_boot.rb`, is the only configuration
  point. Before `Rails.application.initialize!` it moves the database
  (`DB_NAME`), schema dump (`SCHEMA`), Rails log, secret (in-memory
  `secret_key_base`) and attachments into the git-ignored `e2e/.run/`,
  recreated every run, and raises if the database path is outside it (S081).
- **Why `SCHEMA`**: `redmine:plugins:migrate` dumps the schema unconditionally,
  so `dump_schema_after_migration = false` is not enough (S081).
- **DB preparation is in-process** (`prepare_db.rb`) so migration output goes
  to the E2E log, not `log/development.log`. A `bundle exec rake` would write
  to the shared log (S081).
- **Server lifecycle**: Playwright's `webServer` runs `e2e/server/start.sh`
  with `reuseExistingServer: false`; a busy port 4000 fails the run before
  anything is created. `start.sh` `exec`s puma, not `rails server`, because the
  latter writes `tmp/pids/server.pid`, shared with port 3000 (S081).
- **Why `e2e/.run/` is safe**: Redmine registers only a plugin's `app/` and
  `lib/` as watchable dirs, so SQLite writes there do not trigger reloads in
  the port-3000 server (S081).

## Rejected alternatives

- `config/environments/e2e.rb` plus a `database.yml` entry: files in the
  Redmine root (S081).
- `config/additional_environment.rb`: also read by the port-3000 server (S081).
- `globalSetup` starting the server: would reimplement the port check and
  cleanup `webServer` already provides (S081).

## Gotchas

- `config/ai_helper/config.yml` (Langfuse, logger) and `config.json` (MCP) are
  read from the Redmine root and are **not** isolated: a `logger:` section
  writes the plugin log under the root's `log/`, and Langfuse settings send
  real traces. Qdrant, Langfuse and MCP are out of E2E scope (S081).
- The E2E database holds the model profiles' API keys by design, so key
  scanning excludes `e2e/.run/db/` (S081).

> Related finding, fixed by S083: `access_key` was absent from Redmine's
> `filter_parameters` (`:password, :salt, :token, :twofa_totp_key, /\Akey\z/`),
> so a real install logged a model profile's key in plain text when the form
> was submitted, and the E2E boot carried its own `config.filter_parameters <<
> :access_key` for its server. The plugin now registers the filters itself and
> the boot entry was removed, so the E2E secret scan checks the plugin's filter
> (S083, [Secret Log Filter Registration](./secret-log-filter-registration.md)).
