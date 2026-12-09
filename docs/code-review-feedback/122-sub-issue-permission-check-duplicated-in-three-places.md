# CRF-122: The add_issues and manage_subtasks check was written in three places and the test member setup in five

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `091-fix-sub-issue-permission`
**Files**: app/controllers/concerns/ai_helper/sub_issue_creation.rb, app/controllers/ai_helper_controller.rb, app/views/ai_helper/issues/subissues/_description_bottom.html.erb, lib/redmine_ai_helper/agents/issue_read_agent.rb, lib/redmine_ai_helper/tools/issue_update_tools.rb, lib/redmine_ai_helper/util/permission_checker.rb, test/test_helper.rb
**Category**: readability
**Related**: CRF-012, CRF-031, CRF-115, CRF-119

## Feedback

The same `add_issues` plus `manage_subtasks` condition was spelled in the concern, the agent and the view, so one could be changed and the others left behind. Five test files repeated the role, user and member creation. The tracker lookup ran once per draft inside the loop, and the `manage_subtasks` check sat after the custom field handling, away from the other permission checks.

## Original Code

```ruby
User.current.allowed_to?(:add_issues, @issue.project) &&
  User.current.allowed_to?(:manage_subtasks, @issue.project)
```

## Fix

Added `PermissionChecker.sub_issue_creatable?` and used it in all three places, added `create_project_member` to `test/test_helper.rb`, fetched the addable tracker IDs once before the loop, and moved the `manage_subtasks` check next to the other permission checks in `create_new_issue`.

## Root Cause

The AI added each guard where the nearby code needed it and did not grep for the same condition elsewhere. It did not look at `PermissionChecker`, which already holds the shared permission decisions, or for test helpers before writing member setup.

## Prevention

When a permission condition is written a second time, move it to `RedmineAiHelper::Util::PermissionChecker` and use it from every caller. Before writing role, user and member setup in a test, grep `test/` for an existing helper and add one to `test/test_helper.rb` when the setup appears a third time. Fetch a value used in a loop once before the loop.

**Promoted to**: Not yet
