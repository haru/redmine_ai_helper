# ADR-075: Apply the AI Helper data access rule to closed projects in the time entry listing

**Date**: 2026-12-01
**Status**: Accepted

## Context

The new read tool `list_time_entries` selects entries across projects, so it also meets closed projects. `view_ai_helper` is not a read permission, and under ADR-036 a closed project with the `ai_helper` module enabled is denied, while one with the module disabled is allowed under `all_projects_scope`.

## Decision

Decided by the user: the tool applies the existing AI Helper data access rule to closed projects, with no exception. Time logged on an excluded closed project is missing from the list and the totals, and the tool description says so.

## Consequences

- Positive: one data access rule stays in force for every tool; no write or read path is widened.
- Negative: totals can differ from Redmine's "Spent time" page when closed projects are excluded.

## Alternatives Considered

- Including closed projects in this tool only: changes an access rule; rejected by the user.
- Excluding closed projects and reporting that hours were left out: rejected by the user.
