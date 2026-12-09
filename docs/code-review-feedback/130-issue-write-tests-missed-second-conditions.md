# CRF-130: Issue write authorization tests never drove the second condition of two-part guards or a renamed argument

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `093-fix-issue-update-visibility`
**Files**: test/unit/tools/issue_update_tools_test.rb
**Category**: test-gap
**Related**: CRF-120, CRF-125

## Feedback

- The tracker and status guards are `allowed list && safe_attribute?`, but every test ran with `edit_issues`, so removing the `safe_attribute?` half failed nothing.
- `version_id` → `fixed_version_id`, the only argument whose name differs from its attribute, had no test; a wrong mapping skipped the check.
- Creating a private issue succeeded only as an administrator (CRF-120).
- The administrator relation test asserted only that the relation count did not change.
- Other cases had no test:
  - `parent_issue_id: 0` on an issue without a parent;
  - read-only, stored and multi-value custom fields;
  - a non-initial allowed status on create.

## Original Code

```ruby
setup { @user, @role = create_project_member(%i[edit_issues add_issue_notes]) } # every status/tracker test
assert_no_difference "IssueRelation.count" do  # admin add + remove
```

## Fix

- Added a context for a role with add_issues + add_issue_notes (status and tracker refused), and a read-only `fixed_version_id` test.
- Added a non-admin `set_issues_private` create test.
- The admin relation test now asserts which relations exist.
- Added the remaining edge cases.
- Removing the status half, the tracker half or the mapping now fails a test; this was checked by temporarily removing each one.

## Root Cause

The AI wrote one denial test per guard, using the role from the shared context, without asking which half of a compound condition that role could fail. It treated the argument→attribute map as data rather than as a branch that needs a test.

## Prevention

For a guard that joins two conditions with `&&`, write one test per condition in which only that condition is false, and run each with that condition removed. A mapping table that renames keys gets a test for every entry whose key and value differ.

**Promoted to**: AGENTS.md
