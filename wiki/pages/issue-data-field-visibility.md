---
title: Field-Level Visibility of AI Helper Data
type: decision
sources: [S079]
updated: 2026-12-12
---

# Field-Level Visibility of AI Helper Data

GHSA-62wm-j2xx-55c8: the data AI Helper builds for the LLM and for panels must show
what the viewer sees in Redmine, not more. The decision and its alternatives are in
[ADR-085](../../docs/adr/085-ai-helper-data-follows-redmine-field-visibility.md) (S079).

## What follows Redmine's rules

- The issue data (`IssueJson#generate_issue_data`, used by `read_issues`, similar-issue search,
  create/update results, reply, summary and note prompts) uses Redmine's own methods for
  `User.current`: `visible_journals_with_index`, `Journal#visible_details`,
  `visible_custom_field_values` and `Changeset.visible`, so other users' private notes,
  role-restricted custom fields (values and journal details) and unseen revisions are left out (S079).
- `search_issues`, `read_project` and `version_info` apply the same custom-field and spent-time
  rules. `version_info` sums `estimated_hours` over the visible fixed issues only (S079).
- `get_metrics` starts from `project.issues.visible(user)`, counts only the journals Redmine
  shows that user, and computes repository metrics only with `view_changesets` (S079).
  See [Project Health Report](./health-report.md).

## Omit, do not zero

Without `view_time_entries` the keys `spent_hours` and `total_spent_hours`
(`IssueJson::SPENT_TIME_KEYS`), the workload keys in
`ProjectMetricsCalculator::SPENT_TIME_WORKLOAD_KEYS` and `estimation_accuracy_metrics` are
removed, not set to 0 or `nil`, because the LLM would read a zero as a measured value (S079).
The similar-issues panel then renders no checkbox or hours for that row, and the report
prompts tell the LLM to omit the repository section and the spent-time figures when they are
absent, never to claim there is no repository (S079).

## Viewer of the content analysis

`IssueContentAnalyzer#analyze(issue, viewer:)` takes a required `viewer` that is a `User`
(sees what Redmine shows that user) or `nil` (vector data creation, which has no real user:
every private note is dropped); any other type raises `ArgumentError` (S079). The similar-issue
query passes `User.current`. See [Issue AI Features](./issue-ai-features.md).

## Errors are not swallowed

`AssignmentSuggestion#suggest_from_history` rescues only `RubyLLM::Error` and `Faraday::Error`,
and `VectorTools` no longer skips an issue whose data cannot be built, so a defect in the
visibility code is raised instead of looking like an empty result (S079).

## Upgrade steps

- The migration `DeleteIssueSummaryCaches` deletes cached issue summaries (wiki summaries stay);
  a summary is generated again when a user asks for it (S079).
- Vector data built before the fix may contain private note text, and `vector:regist` does not
  analyse unchanged issues again, so run `vector:destroy`, then `vector:generate` and
  `vector:regist` (S079).

## Rejected alternatives

Copying the private-note rule into the plugin (it can drift), a `user:` argument on
`generate_issue_data`, `allowed_to_view_all_time_entries?` for spent time, reading
`User.current` inside the analyzer, and zeroing hidden numbers (S079).
