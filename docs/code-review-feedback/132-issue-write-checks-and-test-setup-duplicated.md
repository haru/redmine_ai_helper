# CRF-132: Issue write checks repeated a 13-argument call and the visibility rule, and tests repeated the member setup

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `093-fix-issue-update-visibility`
**Files**: lib/redmine_ai_helper/tools/issue_update_tools.rb, test/test_helper.rb, test/unit/tools/issue_update_tools_test.rb, test/unit/tools/issue_tools_test.rb, test/functional/ai_helper_mcp_controller_test.rb
**Category**: readability
**Related**: CRF-122, CRF-127

## Feedback

- The `requested_changes(...)` call and its `is_private || nil` workaround were pasted into both tools.
- The parent `0` → `nil` rule was worked out twice.
- The relation removal loop repeated the visibility rule inline.
- The custom-field loop was duplicated.
- The "own issues only" member setup (`create_project_member` + `role.update!(issues_visibility:)` + `User.current =`) was written six times across three test files.
- One test duplicated another.

## Original Code

```ruby
@user, @role = create_project_member(perms)
@role.update!(issues_visibility: "own")
User.current = @user
```

## Fix

- New private helpers: `requested_custom_values`, `visible_issue` and `describe_value`.
- `requested_changes` now owns the `is_private` rule, and the parent ID is converted once.
- `create_project_member` takes `issues_visibility:`, and `sign_in_project_member` returns `[user, role]` and is used throughout.
- The duplicate test was merged.

## Root Cause

The AI added each check next to the code it guarded in both tools, and copied the test setup from the nearest test instead of extending `ProjectMemberTestHelper`, although CRF-122 and CRF-127 had flagged the same setup duplication.

## Prevention

Before writing role/member setup in a test, grep `test/test_helper.rb`; if the needed variant is missing, add a keyword to the shared helper instead of adding lines after it. When two tool methods need the same derived value, compute it in one private method on the first copy.

**Promoted to**: AGENTS.md
