# SF-073: Secret-leak audit stopped at the request log and put the SQL log filter out of scope

**Date**: 2026-12-20
**Feature**: specs/107-filter-secret-params-log (branch `107-filter-secret-params-log`)
**Artifact**: spec.md (Clarifications, new FR-009, SC-001, Assumptions)
**Category**: scope-gap
**Related**: SF-070

## Feedback

During `/speckit-plan`, the AI found in `log/test.log` that the model profile API key
is also written in plain text in the SQL log bind values
(`[["access_key", "test_key"], ...]`) whenever the log level is debug
(development/test default; Redmine's production default is `:info`). Those bind
values are filtered by `ActiveRecord::Base.filter_attributes`, which the spec had
excluded. Asked whether to include them, the user chose "include".

## What the AI Wrote

- Assumptions: "The only leak path this spec covers is the Rails request log
  ("Parameters:" line). … The display in ActiveRecord objects' `inspect`
  (`filter_attributes`) is also out of scope."
- FR-001/FR-002 and SC-001 spoke only of the request log.

## Correction

- Clarifications: new session "2026-12-20 (plan)" recording the question and answer.
- New FR-009: SQL log bind values and `inspect` hide attributes whose name contains
  `access_key` / `api_key`, with no administrator setup, and an automated test checks
  the SQL log on save.
- SC-001: the actions that save also show the unique key 0 times in the SQL log at
  debug level.
- Assumptions: the covered paths are the request log and the SQL log / `inspect`
  controlled by `filter_attributes`.

## Root Cause

The audit started from the advisory's wording ("the Parameters: line") and grepped
for parameter names, forms and the plugin's own logger. It treated
`filter_attributes` as an `inspect`-only setting and excluded it without reading
`ActiveRecord::LogSubscriber`, which uses the same filter for SQL bind values. It
never searched an existing log file for a known test key value, which would have
shown the second line at once.

## Prevention

When a spec fixes a secret leaking into a log, search an existing log file
(`log/test.log`, `log/development.log`) for a value the tests use for that secret, and
list every kind of log line it appears in (request parameters, SQL binds, exception
messages, plugin log) as in or out of scope. Before excluding a framework setting,
read which log subscribers use it.

**Promoted to**: Not yet
