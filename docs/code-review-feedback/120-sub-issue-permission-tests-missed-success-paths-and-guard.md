# CRF-120: Sub-issue permission tests missed the non-admin success paths, one guard and the MCP entry point

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `091-fix-sub-issue-permission`
**Files**: test/unit/agents/issue_read_agent_test.rb, test/unit/tools/issue_update_tools_test.rb, test/functional/ai_helper_view_hook_test.rb, test/functional/ai_helper_mcp_controller_test.rb, specs/091-fix-sub-issue-permission/tasks.md
**Category**: test-gap
**Related**: CRF-010, CRF-033, CRF-051, CRF-091, CRF-117

## Feedback

Reviewers found that:
- the `add_issues` condition of `authorize_sub_issue_creation` could be removed without any test failing, yet tasks.md T025 said every guard had been removed one by one and the tests had failed;
- the new `manage_subtasks` checks in `generate_sub_issues_draft` and `create_new_issue` were tested only for denial, and the existing success tests ran as an administrator, for whom `allowed_to?` is always true;
- `create_new_issue(validate_only: true, parent_issue_id:)` and the MCP entry point had no test;
- the test that hides the generator button did not assert that the surrounding description region was rendered.

## Original Code

```ruby
# only the denial was tested, as a member without manage_subtasks
should "deny a user without manage_subtasks and not call the LLM" do
```

## Fix

Added a non-admin success test for the agent, a non-admin sub-issue success test for `create_new_issue`, a `validate_only` test with a parent, an MCP test that a restricted tracker creates no issue, and an `#issue_description_wiki` assertion in the hiding test. T025 now states that the `add_issues` condition cannot fail a test alone and is kept as defence in depth.

## Root Cause

The AI wrote a denial test per new guard but no success test for a non-admin, because the existing success tests were already green as an administrator. It did not check whether Redmine's `Issue.allowed_target_trackers` already implies the `add_issues` condition, so it recorded that every guard had been removed and caught without trying that one.

## Prevention

For every permission guard, add a success test that runs as a non-admin holding exactly the required permissions, because an administrator passes any `allowed_to?` check. Before writing that a guard was removed and its test failed, remove that guard and run the test; if the same outcome comes from another layer, say so instead of recording a pass. Add one test through each entry point (screen, chat, MCP) that reaches a shared guard.

**Promoted to**: AGENTS.md
