---
title: Sub-issue Creation Authorization
type: decision
sources: [S068, S070]
updated: 2026-12-09
---

# Sub-issue Creation Authorization

Redmine permissions applied when the plugin creates issues (ADR-077, S068).
Split from [Issue AI Features](./issue-ai-features.md).

## Draft screen

Generating drafts and registering them both require, in the parent issue's
project, `add_issues`, `manage_subtasks` and at least one tracker the user may
add issues with; otherwise the response is 403 and the LLM is not called
(S068). The button checks `add_issues` and `manage_subtasks` only; like
Redmine's own "add subtask" link (which checks `manage_subtasks` alone) it
does not check trackers (S068).

The `add_issues` condition is implied by the tracker condition (only roles
with `add_issues` count) and, for a closed project, by the `manage_subtasks`
condition, so no test can fail on removing it alone; it stays as defence in
depth (S068).

A draft with a tracker the user may not use stops registration with an error;
drafts before it stay saved (S068).

## `create_new_issue` (chat and MCP)

The tool, including `validate_only`, rejects a disallowed tracker, and a
`parent_issue_id` without `manage_subtasks` (S068). `update_issue` and the
visibility of parent and related issues are covered by
[Issue Write Tools Authorization](./issue-write-tools-authorization.md) (S068, S070).

## Gotcha

Assigning `tracker_id` or `parent_id` directly skips `Issue#safe_attributes=`;
saving only checks that the tracker is enabled in the project. Use the class
method `Issue.allowed_target_trackers(project, user)`: the instance method also
returns the issue's current tracker, allowed or not (S068).
