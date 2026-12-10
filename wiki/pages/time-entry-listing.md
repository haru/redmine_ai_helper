---
title: Time Entry Listing
type: component
sources: [S066, S073]
updated: 2026-12-10
---

# Time Entry Listing

`list_time_entries` lists individual time entries by work date, for timesheet questions (S066).
It is the only function of the `TimeEntryTools` provider; entry formatting lives in
`Util::TimeEntryJson`. `ProjectAgent` offers it in chat, and the MCP server picks it up without
registration because it collects every `BaseTools` subclass (S066). See
[Tool System](./tool-system.md).

## Selection

- One relation serves the list, the count and the total: `TimeEntry.visible`, joined with the user,
  restricted by `PermissionChecker.data_access_condition` (S066).
- Without `user_id` and `all_users` only the current user's entries are returned. The two cannot be
  combined; a user who is not visible is reported as not found (S066).
- Non-administrators cannot name a locked user, because only active users are visible to them;
  `all_users` still returns that user's entries (S066).
- With `project_id`, subprojects follow `Setting.display_subprojects_issues?`, selected by the
  project tree range, and each one is still permission filtered (S066).
- Dates must be real `YYYY-MM-DD` dates. Arguments are validated in the tool because chat tool calls
  are not checked against the schema (S066).

## Result

- Order: work date and creation time descending, then ID, as on the "Spent time" page (S066).
- At most 100 entries; `total_count` and `total_hours` cover all matches and `truncated` marks a
  partial list. There is no pagination (S066).
- The issue subject is returned only when the issue is visible to the user; otherwise only the ID
  (S066).

## Closed projects

The tool has no exception to the data access rule: a closed project with the `ai_helper` module
enabled is denied, so its hours are missing from the list and from the totals, which can then differ
from the "Spent time" page. Including them, or reporting that hours were left out, was rejected by
the user (S066). See [All-Projects Data-Access Scope](./all-projects-data-access-scope.md).

## Gotchas

- `TimeEntry#hours` returns a Rational, which JSON renders as a string such as `"23/60"`; convert
  with `to_f.round(2)` (S066).
- Only identifiers and names of linked records are returned, never whole records, and this tool never
  reads a column that Redmine does not define (S066). `list_project_activities` used to return whole
  records in `event_url` and failed on JSON conversion when such a column held invalid UTF-8 (issue
  #586); it now returns a path string on the Redmine host (S073, ADR-082). See
  [Activity event_url as a Path](./activity-event-url-path.md).
