# CRF-159: Journal-count test covered private notes but not role-hidden custom-field changes

**Date**: 2026-12-12
**Source**: GitHub Copilot (PR #604)
**Feature**: branch `bugfix/102-fix-issue-data-visibility` / PR #604
**Files**: test/unit/project_metrics_calculator_test.rb, lib/redmine_ai_helper/project_metrics_calculator.rb
**Category**: test-gap
**Related**: CRF-156, CRF-051

## Feedback

`calculate_update_frequency_metrics` counts journals with `visible_journals_with_index`, which hides two kinds of journal: another user's private note, and a journal whose only content is a change to a custom field the viewer's role cannot see. The test covered only the first kind, so a regression that counted hidden-field activity would pass.

## Original Code

```ruby
create_private_note_pair(issue, member, "private")
assert_equal 2, metrics[:total_updates]
```

## Fix

Added a test with a journal holding only a `cf` detail for a role-restricted custom field. A member without the role gets `total_updates == 0`; a member with the role gets `1`. Replacing `visible_journals_with_index(User.current).size` by `journals.size` makes both journal-count tests fail. Not yet committed at the time of recording.

## Root Cause

The test was written for the case the spec named (private notes, FR-019) instead of for every reason `visible_journals_with_index` can drop a journal. The same helper already had a hidden-detail case in `issue_json_test.rb`, which was not consulted.

## Prevention

When code delegates filtering to a Redmine method, list every condition that method filters on (read its source) and write one test per condition, each with a record that only that condition removes. Grep the other visibility tests for fixtures that already model a condition and reuse them.

**Promoted to**: Not yet
