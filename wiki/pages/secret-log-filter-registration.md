---
title: Secret Log Filter Registration
type: decision
sources: [S083]
updated: 2026-12-20
---

# Secret Log Filter Registration

The plugin registers `%i[access_key api_key]` in two Rails filter lists so API keys stay out of three log paths — the request log "Parameters:" line, the SQL log bind values and `#inspect` (ADR-089, GHSA-wrrm-62r6-qjpj, S083).

## Why the plugin must do it

Redmine core filters only `:password, :salt, :token, :twofa_totp_key, /\Akey\z/`, none of which matches `ai_helper_model_profile[access_key]` or `ai_helper_setting[vector_search_api_key]` (S083). Until this decision both values reached the request log "Parameters:" line and, at log level debug, the SQL log bind values and `#inspect`.

## The two Rails mechanics the fix relies on (S083)

- The request log builds its filter from `Rails::Application#env_config`, which memoizes **the same Array object** as `config.filter_parameters`. Entries must therefore be appended in place; `+=` would replace the Array and silently miss the memoized copy.
- Rails copies `filter_parameters` to `ActiveRecord::Base.filter_attributes` only once, in the `active_record.set_filter_attributes` initializer. A filter added after boot reaches the request log but not the SQL log, so `filter_attributes` must be extended separately. The setter resets the memoized `inspection_filter`, which the SQL bind rendering and `#inspect` read.

## Decision (S083)

`RedmineAiHelper::SecretParameterFilter` (`lib/redmine_ai_helper/secret_parameter_filter.rb`) holds `PATTERNS = %i[access_key api_key]` and an idempotent `.install`, called once at top level of `init.rb` before `Redmine::Plugin.register`:

- `config.filter_parameters`: `concat(PATTERNS - list)` — in place, only missing entries.
- `ActiveRecord::Base.filter_attributes`: assign `filter_attributes | PATTERNS`.

`init.rb` runs inside `to_prepare` (boot plus every development reload), so only-missing appends keep the lists from growing. The list is hard-coded, not configurable. Symbols compile to unanchored regexps, so the match is partial — the same way core's `:token` hides `max_tokens` — and parameters of other plugins containing these words are filtered too, which is intended; Redmine core's admin settings forms post `settings[sys_api_key]` and `settings[mail_handler_api_key]`, which are now hidden in the request log as well (S083).

## Scope limits (S083)

- SQL log: only bind values are filtered. `mysql2` and `trilogy` default to `prepared_statements: false`, so Rails writes values into the SQL text (`SubstituteBinds`) and a debug-level log still holds a saved key. Use the production default log level `info` or set `prepared_statements: true` in `config/database.yml`. Masking the literals through a `LogSubscriber` patch was rejected by the user.
- Not covered: exception messages, the plugin's own `ai_helper_logger`, HTTP client debug output.
- `#inspect` uses the model class's own filter list; a model that sets its own `filter_attributes` does not inherit the patterns (no Redmine core or plugin model does today).
- Precondition: Redmine does not call `load_defaults`, so `config.precompile_filter_parameters` is unset. If enabled, Rails would replace the list's entries with one compiled Regexp and the Symbols would be appended again after each reload (filtering still works). "Once each" holds per Symbol entry.

## Alternatives rejected (S083)

- Inline code in `init.rb`: no unit-testable idempotency entry point.
- A plugin `config/initializers/*.rb`: Redmine's loader only runs `init.rb`.
- `+=` on `filter_parameters`: misses a memoized `env_config`.
- Only `config.filter_parameters`: leaves SQL bind values in plain text.
- Keeping the E2E boot's own `:access_key` entry: would hide a plugin-filter regression from the E2E secret scan (removed; see [E2E Redmine Isolation](./e2e-redmine-isolation.md)).

Keys entered before the fix remain in already written logs; README documents key rotation and log cleanup (S083). Tests: `test/unit/lib/secret_parameter_filter_test.rb` (idempotency) and `test/integration/ai_helper_secret_parameter_log_test.rb` (fails when the `init.rb` call is removed, per CRF-051).
