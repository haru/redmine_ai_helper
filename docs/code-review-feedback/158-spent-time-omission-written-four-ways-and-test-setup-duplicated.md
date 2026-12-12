# CRF-158: The spent-time omission and the member-login test setup were written several different ways

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/102-fix-issue-data-visibility`
**Files**: lib/redmine_ai_helper/util/issue_json.rb, lib/redmine_ai_helper/tools/issue_search_tools.rb, lib/redmine_ai_helper/tools/version_tools.rb, lib/redmine_ai_helper/tools/project_tools.rb, test/test_helper.rb
**Category**: readability
**Related**: CRF-152, CRF-104

## Feedback

The rule "remove the spent-time keys without `view_time_entries`" was written with `except` plus `unless`, a ternary, `delete` and a one-call wrapper `workload_for`; the issue key list existed in two files. Tests repeated `create_project_member` followed by `User.current = User.find(...)` 13 times and the foreign/own private note pair 6 times, and a helper had a `||` fallback for a missing fixture.

## Original Code

```ruby
version_hash.delete(:spent_hours) unless User.current.allowed_to?(...)
user.allowed_to?(...) ? data : data.except(:spent_hours, :total_spent_hours)
```

## Fix

One constant, `IssueJson::SPENT_TIME_KEYS`, used by both issue paths with the same `except ... unless` idiom, with a sync test; `workload_for` inlined; `login_as_project_member` and `create_private_note_pair` added to `test/test_helper.rb` and used by the new tests; the helper's fallback removed. Not yet committed at the time of recording.

## Root Cause

Each tool was edited in turn as its test went green, so each got the local idiom. Nobody compared the finished edits side by side, and the test setup was copied from the previous test instead of being moved to the shared helper when the second file needed it (AGENTS.md CRF-140 rule).

## Prevention

After the last edit of a rule that appears in several files, put the key list in one constant, write the same idiom everywhere, and add a sync test. When a second test file needs a setup, add a helper to `test/test_helper.rb` in that change.

**Promoted to**: Not yet
