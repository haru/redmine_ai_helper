# ADR-089: The plugin registers the secret log filters itself

**Date**: 2026-12-20
**Status**: Accepted

## Context

The model profile form sends its API key as `ai_helper_model_profile[access_key]` and the vector search tab sends the Qdrant key as `ai_helper_setting[vector_search_api_key]`. Redmine core's `config.filter_parameters` (`[:password, :salt, :token, :twofa_totp_key, /\Akey\z/]`) matches neither, so both values reached the Redmine log in plain text: in the request log "Parameters:" line, and — at log level debug — in the SQL log bind values and in `#inspect` (GHSA-wrrm-62r6-qjpj, research R-002). The workaround of adding entries in `config/additional_environment.rb` requires an administrator step and does not reach the SQL log path either (research R-001: Rails copies `filter_parameters` to `ActiveRecord::Base.filter_attributes` only once, in the `active_record.set_filter_attributes` initializer).

## Decision

A new module `RedmineAiHelper::SecretParameterFilter` (`lib/redmine_ai_helper/secret_parameter_filter.rb`) holds `PATTERNS = %i[access_key api_key]` and an idempotent `.install`, and `init.rb` calls it once at top level, before `Redmine::Plugin.register`:

- `Rails.application.config.filter_parameters` gains the patterns with `concat(PATTERNS - list)` — an in-place append of only the missing entries. In place because `Rails::Application#env_config` memoizes the very same Array object for the request log; `+=` would replace the Array and silently miss the memoized copy (research R-001). Only the missing entries because `init.rb` runs inside `Rails.application.config.to_prepare` — once at boot and again on every code reload in development — so the lists must not grow (research R-004). This relies on Redmine not calling `load_defaults`, which leaves `config.precompile_filter_parameters` unset; if it were enabled, Rails would replace the list's entries with one compiled Regexp and the Symbols would be appended again after each reload (filtering would still work). "Once each" holds per Symbol entry.
- `ActiveRecord::Base.filter_attributes` is assigned `filter_attributes | PATTERNS`. The setter resets the memoized `inspection_filter`, which the SQL log bind values and `#inspect` read, so the SQL log is covered by the same two patterns (research R-001, R-004).

The two symbols compile to unanchored regexps in `ActiveSupport::ParameterFilter`, so the match is partial, the same way Redmine core's `:token` hides `max_tokens`: every parameter or attribute whose name contains `access_key` or `api_key` is filtered, in other plugins too. The list is hard-coded in the module, not configurable; the E2E boot's own `config.filter_parameters << :access_key` entry was removed so the E2E secret scan checks the plugin's filter (research R-006).

## Consequences

- Installing the plugin is enough (FR-003): no administrator setup and no `config/additional_environment.rb` edit protects the request log "Parameters:" line, the SQL log bind values and `#inspect`.
- **Scope of the SQL log protection**: `filter_attributes` hides bind values only. `mysql2` and `trilogy` default to `prepared_statements: false` (`default_prepared_statements` in the adapters), where `AbstractAdapter#collector` uses `Arel::Collectors::SubstituteBinds` and writes the values into the SQL text, which no filter list reaches. On those adapters a debug-level log still holds a saved key (`INSERT ... VALUES ('...')`). Remedies for administrators: keep the production default log level `info`, or set `prepared_statements: true` in `config/database.yml`. A `LogSubscriber` patch that masks the literals was rejected by the user to avoid patching Rails internals. Exception messages, the plugin's own `ai_helper_logger` and HTTP client debug output are not covered either.
- Parameters of other plugins that contain `access_key` or `api_key` in their name are filtered as well. This is intended (spec Clarifications 2026-12-20); Redmine core's admin settings forms also post `settings[sys_api_key]` and `settings[mail_handler_api_key]`, which are now hidden in the request log as well (research R-005).
- Keys entered with versions before the fix remain in already written log files; README documents key rotation and log cleanup instead (research R-007).
- Idempotency is unit-tested (`test/unit/lib/secret_parameter_filter_test.rb`); the real-request behaviour is covered by `test/integration/ai_helper_secret_parameter_log_test.rb`, which fails when the `init.rb` call is removed (CRF-051).

## Alternatives Considered

- **Inline code in `init.rb`**: no unit-testable entry point for the idempotency rule; rejected (research R-004).
- **A plugin `config/initializers/*.rb`**: Redmine's plugin loader does not load plugin initializers — `Redmine::PluginLoader` only runs `init.rb`; rejected (research R-004).
- **`config.filter_parameters += ...`**: reassigns the Array, so a memoized `env_config` would keep the old list without the new patterns; rejected (research R-001).
- **Only `config.filter_parameters`** (the spec before the plan clarification): leaves the SQL log bind values in plain text at debug log level; rejected by the user (research R-004).
- **Keep the E2E boot's `:access_key` entry** (harmless duplicate): it would hide a regression of the plugin filter from the E2E secret scan; rejected (research R-006).
