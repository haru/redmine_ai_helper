# ADR-085: AI Helper data follows Redmine's field-level visibility for the viewer

**Date**: 2026-12-12
**Status**: Accepted

## Context

AI Helper builds issue, project, version and health report data for the LLM and for the user (GHSA-62wm-j2xx-55c8). The builders checked whether the viewer may see an issue, but not the field-level restrictions Redmine applies on its own screens: other users' private notes, role-restricted custom fields (values and journal details), spent time (`view_time_entries`) and revisions (`view_changesets`). The data reached users who could not see it in Redmine (research.md R-002 – R-007).

## Decision

- Build the data through Redmine's own visibility methods for `User.current`, read once per entry method (research.md R-001): `Issue#visible_journals_with_index`, `Journal#visible_details`, `Issue#visible_custom_field_values`, `Changeset.visible`, `Project#visible_custom_field_values` and `Issue.visible` (R-002, R-003, R-006, R-007). The rules are not copied into the plugin, so they cannot drift from Redmine's.
- Spent time is governed by `allowed_to?(:view_time_entries, project)` and repository data by `view_changesets`. When the viewer lacks the permission the keys are removed, not zeroed or set to `nil`, so the LLM cannot read "0 hours" as a fact. The same applies to `search_issues`, `version_info`, the health report workload and estimation metrics, and the similar issues panel, which renders no checkbox or hours for a row without `spent_hours` (R-006, R-007, R-008). Tool descriptions say the keys may be omitted (R-009).
- `IssueContentAnalyzer#analyze(issue, viewer:)` takes a required viewer: a `User` sees what Redmine shows that user, `nil` (vector data creation, which has no real user) drops every private note, anything else raises `ArgumentError` (R-005).
- A migration deletes the cached issue summaries, which were built before the fix and are shared across viewers; wiki summaries stay. Sharing a cached summary between viewers is unchanged (R-010).

## Consequences

- Positive: the AI sees what the viewer sees, on every path that builds issue data (chat, MCP, prompts, panels), by construction.
- Positive: a fully permitted viewer gets the same output as before, except journals with neither notes nor visible details.
- Negative: vector data built before the fix may contain private note text, so it has to be rebuilt (`vector:destroy`, then `vector:generate` and `vector:regist`).
- Negative: health report journal counts use `visible_journals_with_index` per issue, a few queries per issue instead of one (R-007).
- Negative: saved health reports and the sharing of a cached issue summary between viewers are unchanged.

## Alternatives Considered

- Copy the private-note and custom field rules into `IssueJson`: rejected, a second copy of Redmine's rules can drift (R-002).
- Add a `user:` argument to `IssueJson#generate_issue_data`: rejected, every caller would pass `User.current` (R-001).
- `User#allowed_to_view_all_time_entries?` for spent time: rejected by the user; `view_time_entries` is used (R-003).
- Read `User.current` inside the analyzer: rejected, the rake task has no real user and would depend on what `User.current` happens to be (R-005).
- Zero the hidden numbers instead of removing the keys: rejected, a zero reads as a measured value.
