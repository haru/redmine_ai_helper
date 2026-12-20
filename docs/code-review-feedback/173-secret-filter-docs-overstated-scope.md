# CRF-173: Secret log filter docs overstated what the filters cover

**Date**: 2026-12-20
**Source**: Local AI review (speckit-review-run: code, comments)
**Feature**: branch `107-filter-secret-params-log` (GHSA-wrrm-62r6-qjpj)
**Files**: lib/redmine_ai_helper/secret_parameter_filter.rb, init.rb, README.md, docs/adr/089-plugin-registers-secret-log-filters.md, wiki/pages/secret-log-filter-registration.md, specs/107-filter-secret-params-log/research.md
**Category**: doc-comment
**Related**: CRF-005, CRF-007, CRF-163

## Feedback

1. README, ADR-089, the wiki page and the code comments said the SQL log is covered (and the wiki said keys "never reach the Redmine log"). `ActiveRecord::Base.filter_attributes` hides only bind values. `mysql2` and `trilogy` default to `prepared_statements: false`, so `AbstractAdapter#collector` uses `SubstituteBinds` and writes the values into the SQL text; a debug-level log still holds a saved key on MySQL, Redmine's default database.
2. ADR-089 and the wiki said Redmine core has no request parameter whose name contains `api_key`. `settings[sys_api_key]` and `settings[mail_handler_api_key]` exist; `setting_text_field` builds the names at render time, so the research grep of `app`, `lib` and `config/routes.rb` missed them.
3. The "lists never grow" and "each exactly once" claims omitted their preconditions (`precompile_filter_parameters` unset; Symbol entries only).

## Original Code

"...so the SQL log is covered by the same two patterns"; "Redmine core has no request parameter whose name contains these words (research R-005)"; "API keys never reach the Redmine log".

## Fix

Scope stated in the module YARD, `init.rb`, README (with remedies: log level `info`, or `prepared_statements: true`), ADR-089, wiki and research R-005; the two core parameters are named; the preconditions are written down. A `LogSubscriber` patch that masks SQL literals was offered and rejected by the user.

## Root Cause

The AI verified the bind-value path (`inspection_filter`) in the Rails source and generalised it to "the SQL log" without reading the other path that fills the SQL text, and without checking the adapters' `prepared_statements` default. The R-005 absence claim came from a grep over source files that cannot see names assembled by a view helper. AGENTS.md already asks for scoped claims and a check of every path before "no/never/always" (CRF-005, CRF-163), but the claim was written first and the paths were not listed.

## Prevention

Before a doc or comment says a filter or guard covers a log, list every code path that writes to that log (for the SQL log: bind values and inlined SQL text, per adapter `default_prepared_statements`) and name which are covered. Before writing that a parameter name does not exist in Redmine core, also grep the view helpers that build names at render time (`setting_text_field`, `form_for` with a symbol) and `config/settings.yml`, not only `app`, `lib` and routes.

**Promoted to**: Not yet
