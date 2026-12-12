# CRF-156: Visibility tests skipped the date and version paths, one could not fail, and two were weak

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/102-fix-issue-data-visibility`
**Files**: test/unit/tools/project_tools_test.rb, test/unit/agents/issue_read_agent_test.rb, test/unit/util/issue_json_test.rb, lib/redmine_ai_helper/tools/project_tools.rb
**Category**: test-gap
**Related**: CRF-051, CRF-033

## Feedback

`get_metrics` was tested for invisible issues only without dates or a version, although the health report calls it with a date range and with a version. The note-context test asserted the absence of a foreign private note that `select_note_candidates` already drops, so it passed without the guard. The relation-detail test used a journal without notes, which Redmine drops whole, so the detail filter was never the cause. The key-order test checked one neighbour key. `calculate_repository_metrics` ran before the `view_changesets` check and its result was thrown away.

## Original Code

```ruby
# only get_metrics(project_id: 1)
# journal created with notes: ""
# assert_equal %i[total_estimated_hours created_on], keys.values_at(...)
```

## Fix

Added range and version tests for `get_metrics`, a note-context test that captures the issue data handed to `select_note_candidates`, a relation-detail test with a note, a key-order test against the full-permission keys, and a test that repository metrics are not computed without the permission (which moved the computation behind the check). Not yet committed at the time of recording.

## Root Cause

The tests were written from the contract list (C-4.1) one entry point at a time instead of from the callers of `get_metrics`. The guard-removal check showed each guard failing, but not that each test failed because of that guard and not because of another layer.

## Prevention

For each guard, name every entry point that reaches it (grep the callers) and write a test per path. When another layer produces the same outcome, arrange the input so only the guard can (assert on the data handed to the next layer). A test over a filter uses a record the filter's neighbours would keep, so only the filter can remove it.

**Promoted to**: Not yet
