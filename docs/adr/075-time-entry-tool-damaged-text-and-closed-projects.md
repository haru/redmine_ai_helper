# ADR-075: Replace damaged text in the time entry listing and keep the closed-project access rule

**Date**: 2026-12-01
**Status**: Accepted

## Context

The new read tool `list_time_entries` returns comments, issue subjects and project, user and activity names for many records in one answer. A database can hand back text that is not valid UTF-8 (sqlite returns a damaged text cell as an invalid UTF-8 string and a blob cell as `ASCII-8BIT`), and one such value makes JSON generation fail for the whole answer, so a single record hides a whole period of a timesheet. The project rule is that errors surface immediately and nothing falls back silently.

The same tool selects entries across projects, so it also meets closed projects. `view_ai_helper` is not a read permission, and under ADR-036 a closed project with the `ai_helper` module enabled is denied, while one with the module disabled is allowed under `all_projects_scope`.

## Decision

Both points were decided by the user.

1. `list_time_entries` replaces invalid byte sequences with U+FFFD (`String#scrub`) in every string it returns and marks the affected entry with `text_damaged: true`. Bytes are read as UTF-8 whatever label they carry, so valid text is returned unchanged and unmarked. Stored data and loaded records are not changed. This exception to the no-fallback rule applies to this tool only.
2. The tool applies the existing AI Helper data access rule to closed projects, with no exception. Time logged on an excluded closed project is missing from the list and the totals, and the tool description says so.

## Consequences

- Positive: a damaged value no longer makes the listing fail, and the caller can see which entry is affected.
- Positive: one data access rule stays in force for every tool; no write or read path is widened.
- Negative: the answer can contain text that differs from what is stored. It is marked, not repaired; the stored value still needs fixing by an administrator.
- Negative: other tools keep failing on the same damaged values.
- Negative: totals can differ from Redmine's "Spent time" page when closed projects are excluded.

## Alternatives Considered

- Raising on damaged text: the current behaviour; rejected by the user.
- Guessing a source encoding such as Windows-1252: invents content.
- Cleaning every tool result in `ToolAdapter`: changes all tools and does not cover the chat path.
- Including closed projects in this tool only: changes an access rule; rejected by the user.
- Excluding closed projects and reporting that hours were left out: rejected by the user.
