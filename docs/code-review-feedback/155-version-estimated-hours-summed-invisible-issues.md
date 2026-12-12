# CRF-155: version_info summed the estimated hours of issues the viewer cannot see

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/102-fix-issue-data-visibility`
**Files**: lib/redmine_ai_helper/tools/version_tools.rb, test/unit/tools/version_tool_provider_test.rb
**Category**: permission
**Related**: CRF-059, CRF-090

## Feedback

`version_info` returned `version.estimated_hours`, which sums every fixed issue. Redmine's version page and API sum `visible_fixed_issues`, so a viewer could compare the two and infer the hours of a private issue.

## Original Code

```ruby
estimated_hours: version.estimated_hours,
```

## Fix

`estimated_hours` is `version.visible_fixed_issues.estimated_hours`, as the version page and API do (FR-021). A test with a private 40-hour issue asserts the total equals the visible total and differs from `Version#estimated_hours`. Not yet committed at the time of recording.

## Root Cause

The spec declared `estimated_hours` out of scope because the field has no view permission, and the plan followed the spec. The question "which issues does the sum include" was never asked, although the same view and API block that was cited for `spent_hours` (SF-059) also computes `estimated_hours` from `visible_fixed_issues`.

## Prevention

For every value a changed tool returns, check what set of records it aggregates (`grep` the Redmine view or API that renders the same value for `visible_*` scopes), not only whether the field itself has a permission.

**Promoted to**: Not yet
