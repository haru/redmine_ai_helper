---
title: Activity event_url as a Path
type: decision
sources: [S073]
updated: 2026-12-10
---

# Activity event_url as a Path

`list_project_activities` returns each activity's `event_url` as a path string on the Redmine host
(ADR-082, issue #586) (S073). Redmine's `event_url` is usually a routing Hash, and for time entries
without an issue, changesets and wiki edits some values are whole `Project` records (a time entry on
an issue carries an `Issue`). Serialized unchanged, every column went into the result, and a column
holding invalid UTF-8 broke the JSON conversion (S073). Found by code reading, not reproduced: an
invisible issue's subject and description could leak the same way (S073).

## Decision

The tool calls `event.event_url` without arguments, as Redmine's activity page does (S073):

- Hash: `url_for(hash.merge(only_path: true))`, which matched the activity page link for all nine
  core activity types (S073).
- String: returned as is (S073).
- Anything else: `ArgumentError`. No activity is dropped or given a substitute value, so one
  unusable `event_url` fails the whole call (S073).

The existing callers report the failure: `Mcp::ToolAdapter.call_ruby_tool` returns `isError: true`;
in chat `BaseAgent#dispatch` fails the whole agent task (S073).

## Rejected alternatives

- Named route helpers per activity type: would copy each model's `acts_as_event :url`, drift from
  Redmine and miss types registered by plugins (S073).
- Keeping the Hash with IDs instead of records: the LLM could not use it as a link (S073).
- `event.event_url(only_path: true)`: a plugin's own `event_url` could then differ from the activity
  page (S073).
- `url_for` on any value: the failure would depend on the value (S073).

## Gotchas

- `ActionController::UrlGenerationError` inspects the whole route Hash in its message, so record
  columns would reappear there. The tool rescues that class around `url_for` only and re-raises it
  with the event's class, ID, type and route keys, with `cause: nil` (S073).
- `acts_as_event` calls `.merge(options)` on a Proc or Symbol `:url` result even without arguments,
  so a Proc returning a String raises `NoMethodError`. A String arrives only from a literal `:url`
  or a custom `event_url` (S073).
- The sub-URI prefix comes from `relative_url_root`, in `url_for` and named route helpers alike
  (S073). No scheme or host is returned, so an MCP client outside Redmine has to add them (S073).
- To test a column Redmine does not define: add it in a test class with
  `use_transactional_tests = false` (MySQL DDL commits implicitly), call
  `reset_column_information` at once (PostgreSQL otherwise does not reproduce) and remove it in
  teardown (S073).

## Related

- [Time Entry Listing](./time-entry-listing.md) — returns only identifiers and names of linked
  records.
- [Tool System](./tool-system.md)
