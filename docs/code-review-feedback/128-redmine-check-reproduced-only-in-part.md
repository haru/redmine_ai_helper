# CRF-128: Redmine's field checks were reproduced in part, so a comment-only user could change custom fields and the tracker workflow was read too late

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `093-fix-issue-update-visibility`
**Files**: lib/redmine_ai_helper/tools/issue_update_tools.rb
**Category**: permission
**Related**: CRF-090

## Feedback

- A user with `add_issue_notes` but no `edit_issues` passed `editable?` and could change any custom field visible to the role. `editable_custom_field_values` checks field visibility and the workflow only, not `attributes_editable?`. Redmine checks that through the `custom_field_values` safe attribute (the `safe_attributes` declaration in `Issue`).
- `safe_attribute?("tracker_id")` was evaluated after `tracker_id=`. That setter clears the cached workflow rules, so the rules of the new tracker were used. As a result, a "tracker read-only" rule on the current tracker was bypassed, and a change the screen allows was refused. Redmine's `Issue#safe_attributes=` evaluates it before assigning.

## Original Code

```ruby
issue.tracker_id = tracker_id if tracker_id
# ...
return if issue.allowed_target_trackers(user).exists?(id: issue.tracker_id) && issue.safe_attribute?("tracker_id", user)
editable_ids = issue.editable_custom_field_values(user).map(&:custom_field_id)
```

## Fix

The tracker's safe attribute is read before assignment and passed in as `tracker_editable`. Custom field edits also need `safe_attribute?("custom_field_values", user)`. Both cases have tests that were confirmed red before the fix.

## Root Cause

The AI picked the Redmine method whose name matched each field (`editable_custom_field_values`, `safe_attribute?`) and assumed it covered the whole rule. It did not follow `Issue#safe_attributes=` line by line to see which other conditions apply and in what order relative to the assignments. research.md even said the post-assignment workflow is "the same as Redmine", which is true for other fields but not for the tracker.

## Prevention

When a tool reproduces a Redmine screen's permission rule, trace the method the screen calls (for issues, `Issue#safe_attributes=`) from top to bottom. List every condition it checks for that field and the point at which it checks it, before or after which assignment. Write each one into the plan, and give each a test in which only that condition fails.

**Promoted to**: Not yet
