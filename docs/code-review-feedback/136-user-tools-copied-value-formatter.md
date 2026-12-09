# CRF-136: User tools copied the refused-value formatter and repeated test code

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `094-fix-list-users-sql`
**Files**: lib/redmine_ai_helper/base_tools.rb, lib/redmine_ai_helper/tools/user_tools.rb, test/test_helper.rb
**Category**: readability
**Related**: CRF-127, CRF-132

## Feedback

- `display_value` duplicated `IssueUpdateTools#describe_value`.
- The tests patched users after creating them, repeated the id mapping and stacked assertions that fit a table.

## Original Code

```ruby
def display_value(value)
```

## Fix

`BaseTools#describe_value` is shared by both tools. `create_project_member` takes `user:`, and the tests use `listed_ids` and tables.

## Root Cause

The AI noted in research that the format follows `IssueUpdateTools` and rewrote it instead of moving it.

## Prevention

When a research note says a helper works "as in" another class, move that helper to the common parent instead of writing a second one.

**Promoted to**: Not yet
