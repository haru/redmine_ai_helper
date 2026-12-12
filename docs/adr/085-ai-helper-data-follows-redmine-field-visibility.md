# ADR-085: AI Helper data follows Redmine's field-level visibility for the viewer

**Date**: 2026-12-12
**Status**: Accepted

## Context

AI Helper builds issue, project, version and health report data for the LLM and for the user (GHSA-62wm-j2xx-55c8). The builders checked whether the viewer may see an issue, but not the field-level restrictions Redmine applies on its own screens: other users' private notes, role-restricted custom fields (values and journal details), spent time (`view_time_entries`) and revisions (`view_changesets`). The health report metrics started from every issue of the project, including issues the viewer cannot see, and `version_info` summed the estimated hours of every fixed issue. The data reached users who could not see it in Redmine (research.md R-002 – R-007).

## Decision

- Build the data through Redmine's own visibility methods for `User.current`, read at the entry of each tool or builder and passed on to the Redmine methods (research.md R-001): `Issue#visible_journals_with_index`, `Journal#visible_details`, `Issue#visible_custom_field_values`, `Changeset.visible`, `Project#visible_custom_field_values` and `Issue.visible` (R-002, R-003, R-006, R-007). The rules are not copied into the plugin, so they cannot drift from Redmine's.
- Spent time is governed by `allowed_to?(:view_time_entries, project)` and repository data by `view_changesets`. When the viewer lacks the permission the keys are removed, not zeroed or set to `nil`, so the LLM cannot read "0 hours" as a fact (R-003). Issue `revisions` stays a list filtered with `Changeset.visible` (it can be empty); the `repository_metrics` of the health report is removed as a key. `version_info` sums `estimated_hours` over `visible_fixed_issues` only (R-006, FR-021). The same applies to `search_issues`, `version_info`, the health report workload and estimation metrics, and the similar issues panel, which renders no checkbox or hours for a row without `spent_hours` (R-006, R-007, R-008). Tool descriptions say the keys may be omitted (R-009).
- `IssueContentAnalyzer#analyze(issue, viewer:)` takes a required viewer: a `User` sees what Redmine shows that user, `nil` (vector data creation, which has no real user) drops every private note, anything else raises `ArgumentError` (R-005).
- The health report prompts tell the LLM to omit the repository section and the spent-time figures when they are absent from the data, and not to say that no repository exists or that no time was spent (R-012, FR-022).
- `AssignmentSuggestion#suggest_from_history` rescues only `RubyLLM::Error` and `Faraday::Error`, and the per-result rescue in `VectorTools` is removed, so an error in the visibility code is raised instead of becoming an empty result (R-004).
- A migration deletes the cached issue summaries, which were built before the fix and are shared across viewers; wiki summaries stay. Sharing a cached summary between viewers is unchanged (R-010).

## Consequences

- Positive: the AI sees what the viewer sees, on every path that builds issue data (chat, MCP, prompts, panels), by construction.
- Positive: a fully permitted viewer gets the same output as before, except journals with neither notes nor visible details.
- Negative: vector data built before the fix may contain private note text, so it has to be rebuilt (`vector:destroy`, then `vector:generate` and `vector:regist`).
- Negative: health report journal counts use `visible_journals_with_index` per issue, a few queries per issue instead of one (R-007).
- Negative: saved health reports and the sharing of a cached issue summary between viewers are unchanged.

## Alternatives Considered

- Copy the private-note rule into `IssueJson`: rejected, a second copy of Redmine's rules can drift (R-002).
- Add a `user:` argument to `IssueJson#generate_issue_data`: rejected, every caller would pass `User.current` (R-001).
- `User#allowed_to_view_all_time_entries?` for spent time: rejected by the user; `view_time_entries` is used (R-003).
- Read `User.current` inside the analyzer and treat the anonymous user as "no user": rejected, the anonymous user is also a real viewer state, and the rake task would depend on what `User.current` happens to be (R-005).
- Zero (or `nil`) the hidden numbers instead of removing the keys: rejected, a zero or a null reads as a measured value (R-003, FR-007).
