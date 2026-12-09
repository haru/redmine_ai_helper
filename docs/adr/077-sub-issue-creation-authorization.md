# ADR-077: Check Redmine's issue creation permissions before drafting or creating sub-issues

**Date**: 2026-12-08
**Status**: Accepted

## Context

`generate_sub_issues` and `add_sub_issues` required only `view_ai_helper`, so a user who could not add issues could create them. The sub-issue screen and the `create_new_issue` tool (chat and MCP) also assign the tracker and the parent directly, which bypasses `Issue#safe_attributes=` and with it the per-tracker limit on `add_issues` and the `manage_subtasks` permission.

## Decision

- A `before_action` on both actions calls `deny_access` unless the user has `add_issues` and `manage_subtasks` in the parent issue's project and `Issue.allowed_target_trackers(project, user)` is not empty. It runs before the LLM call and before the first save. `IssueReadAgent#generate_sub_issues_draft` also checks `manage_subtasks`.
- Each draft's tracker must be in `Issue.allowed_target_trackers`. Otherwise that draft is not saved, an error is shown and processing stops; earlier drafts stay saved.
- The tracker options on the draft screen come from the same class method, so the parent's tracker is offered only when the user may add issues with it.
- `create_new_issue`, including `validate_only`, raises `RuntimeError` for a tracker outside that scope, and for a `parent_issue_id` without `manage_subtasks`. The latter is checked before the parent is looked up, so the error does not reveal whether it exists.
- No administrator branch is written; `User#allowed_to?` and `allowed_target_trackers` already handle it.

## Consequences

- Positive: the screen, chat and MCP creation paths apply the same tracker and subtask rules as Redmine's own issue form.
- Negative: the `add_issues` condition in the guard is implied by the tracker condition (`Issue.allowed_target_trackers` only considers roles with `add_issues`) and, for a closed project, by the `manage_subtasks` condition, so no test can fail on removing it alone. It is kept as defence in depth.
- Negative: a user whose role allows no tracker still sees the sub-issue button and gets 403 when generating.
- Not covered: `update_issue` and the visibility check on parent and related issues.

## Alternatives Considered

- **Map `add_sub_issues` to `add_issues` in `init.rb`**: an action maps to only one permission, so `view_ai_helper`, `add_issues` and `manage_subtasks` could not all be required, and it would pass with the `ai_helper` module disabled.
- **Check inside each action**: writes the same check twice.
- **Check only in the agent**: registration does not go through the agent.
- **Build the sub-issue with `safe_attributes=`**: silently replaces a disallowed tracker with a default, and changes how other fields behave.
- **Reject trackers that disable `parent_issue_id`**: not a permission question and outside the specification.
- **Raise only `"Permission denied"` from the tool**: the LLM cannot tell why or retry with another tracker.
- **Return `{ error: }` from the tool**: its existing permission errors are exceptions.
