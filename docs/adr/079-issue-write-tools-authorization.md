# ADR-079: Authorize issue creation and update by field, and hide issues the user cannot see

**Date**: 2026-12-09
**Status**: Accepted

## Context

`IssueUpdateTools#update_issue` loaded the issue with `Issue.find_by` and never checked `visible?`. With `validate_only: true` it returned the subject and description of an issue the user could not see, and without it the tool changed such an issue. Both `update_issue` and `create_new_issue` also assigned every value the caller sent, so a user could set a status the workflow forbids, change a read-only field, set `is_private` or a custom field they may not edit, add a comment without `add_issue_notes`, set a parent without `manage_subtasks`, and add or remove relations without `manage_issue_relations`. Parent and related issues were looked up without a visibility check. Part of GHSA-qfgh-r97h-hmvj (finding 4). The tools are reached from the chat (`IssueWriteAgent`), `IssueTools#validate_new_issue`/`#validate_update_issue` and the MCP endpoint, so one fix in `IssueUpdateTools` covers every caller.

## Decision

- The values are still assigned as before. After assignment and before validation or saving, the checks look only at arguments the caller specified that actually changed the issue. Changes come from ActiveRecord change tracking; custom fields are compared with `value_was`.
- Those arguments are judged with Redmine's public methods: `allowed_target_trackers`, `new_statuses_allowed_to`, `safe_attribute?`, `editable_custom_field_values` and `notes_addable?`. One disallowed value fails the whole request; nothing is dropped or replaced. A value equal to the current one passes. Two details follow Redmine's own `Issue#safe_attributes=`:
  - `safe_attribute?("tracker_id")` is read before the tracker is assigned, so the workflow of the tracker the issue had is used (`Issue#safe_attributes=` checks `tracker_id` before it assigns it).
  - Custom field changes also need `safe_attribute?("custom_field_values")`. `editable_custom_field_values` does not check `attributes_editable?`.
- A custom field that exists but is not enabled for the issue's project and tracker fails the request, because Redmine would drop its value without an error. An ID that names no custom field is still skipped.
- A failure caused by the request is raised as `BaseTools::UserError`. `user_errors_as_result` around both tool bodies turns it into `{ error: message }`. Failures of the system (database and the like) still raise.
- A refused string value is shortened to 100 characters in the message.
- `update_issue` treats an issue the user cannot see exactly like a missing one (`Issue not found. id = N`), before the project scope check. Parent and related issues the user cannot see get the same treatment (`Parent issue not found`, `Related issue not found`).
- Changing or clearing a parent needs Redmine to accept `parent_issue_id` from the user. That means `manage_subtasks`, the right to edit the issue's attributes, and no workflow rule making the parent read-only. The check precedes the visibility check, so the answer does not reveal whether the parent exists. Without `manage_subtasks` the message is `managing subtasks is not allowed`; otherwise it is `parent_issue_id N is not allowed for issue M`. Adding or removing relations needs `manage_issue_relations` in the issue's project. A removal that names a relation to a hidden issue does nothing, as if the relation did not exist.
- All checks run with `validate_only` too, and before anything is saved. Administrators go through the same Redmine methods; there is no administrator branch.
- The checks are private methods of `IssueUpdateTools`; no new class or exception is added.

## Consequences

- Positive: chat, `validate_*` tools and MCP share one rule that matches the Redmine screen, and an unseen issue cannot be read or changed.
- Positive: a refusal no longer stops the chat agent's tool loop. The model sees `{ error: }` with, for example, the allowed statuses, and can retry in the same loop. MCP returns it as `isError: true` without an error-level log entry and backtrace.
- Negative: callers that relied on these two tools raising now get a result hash. `validate_new_issue`/`validate_update_issue` return it unchanged.
- Negative: requests that used to succeed now fail, for example a status the workflow does not allow, or a comment from a user with only `edit_issues`. This is the intended correction.
- `find_similar_issues` in `vector_tools.rb` still tells a missing issue from a hidden one. It is outside creation and update and is not changed here.
- The `safe_attribute?` half of the status and tracker checks can fail on its own. Example: a role with `add_issues` and `add_issue_notes` but no `edit_issues`. `new_statuses_allowed_to` offers its workflow transitions, because a role takes part in the workflow with `add_issues` or `edit_issues` (`Role#consider_workflow?`). `status_id` is only safe with `attributes_editable?` (the `safe_attributes` declaration in `Issue`). Tests cover this case.

## Alternatives Considered

- **Assign with `safe_attributes=` and compare afterwards**: a dropped value does not say which rule dropped it, so the allowed statuses cannot be reported, and for a new issue `safe_attributes=` replaces the tracker, status and private defaults, which changes what is created.
- **Compare requested and current values by hand before assigning**: dates and numbers need their own type conversion, which can differ from ActiveRecord's.
- **`IssueRelation#deletable?` for removal**: it accepts a permission in the related issue's project, so a user could remove relations of an issue in a project where they hold no relation permission. The check uses the issue's own project, like the issue screen.
- **Keep `RuntimeError` (the first version of this decision)**: a tool exception is not rescued by RubyLLM. It ends the chat agent's whole tool loop at `BaseAgent#dispatch`, so the model cannot retry with an allowed value. It also logs a user-caused refusal at error level with a backtrace on MCP. The switch was made after review, on the user's decision; it covers these two tools only.
