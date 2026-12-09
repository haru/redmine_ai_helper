---
title: Issue Write Tools Authorization
type: decision
sources: [S070]
updated: 2026-12-09
---

# Issue Write Tools Authorization

Rules `create_new_issue` and `update_issue` apply (ADR-079, S070). They run for
the chat, `validate_new_issue` / `validate_update_issue` and the MCP endpoint,
and also when `validate_only` is true. Tracker and `manage_subtasks` checks for
new issues are in [Sub-issue Creation Authorization](./sub-issue-creation-authorization.md).

## Visibility

`update_issue` answers `Issue not found. id = N` for an issue the user cannot
see, the same as for a missing one, before the project scope check, so neither
the existence nor the subject or description of a hidden issue is revealed
(S070). Parent and related issues the user cannot see get `Parent issue not
found` / `Related issue not found` (S070). Administrators pass through the same
Redmine methods (S070).

## Fields

Values are assigned as before. Then only arguments that were specified and
changed the issue are judged with Redmine's own methods. The first disallowed
value fails the whole request and nothing is saved. The tool returns
`{ error: message }` (`BaseTools::UserError`), which MCP shows as
`isError: true` (S070):

| Change | Rule |
|--------|------|
| tracker (update) | `allowed_target_trackers`, and `safe_attribute?` read before the tracker is assigned (the old tracker's workflow) |
| status | `new_statuses_allowed_to` and `safe_attribute?`; the error lists the allowed statuses |
| other fields, `is_private` | `safe_attribute?`: edit rights on the issue's attributes, workflow read-only, disabled fields, values derived from subtasks (dates, priority, done ratio), and `set_issues_private` / `set_own_issues_private` for the author |
| custom fields | `safe_attribute?("custom_field_values")` and `editable_custom_field_values`, compared with the value the issue was loaded with; a field not enabled for the issue is refused |
| comment | `notes_addable?` (`add_issue_notes`) |

A value equal to the current one passes. `is_private: false` still does not make
an issue public. A role with `add_issues` and `add_issue_notes` but no
`edit_issues` sees workflow statuses and trackers, yet the `safe_attribute?`
half refuses them (S070). A long refused value is shortened to 100 characters
in the message (S070).

## Parent and relations

Changing or clearing a parent needs Redmine to accept `parent_issue_id`.
That requires `manage_subtasks`, edit rights on the issue's attributes, and no
read-only workflow rule. This is checked before the parent's visibility. The
message names `manage_subtasks` when that permission is missing and
`parent_issue_id` otherwise. Adding or removing relations needs
`manage_issue_relations` in the issue's own project. Removing a relation to a
hidden issue does nothing (S070).

## Not covered

`find_similar_issues` in `vector_tools.rb` still tells a missing issue from a
hidden one (S070).
