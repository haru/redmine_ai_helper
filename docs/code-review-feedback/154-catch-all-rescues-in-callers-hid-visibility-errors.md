# CRF-154: Catch-all rescues in callers turned visibility errors into empty results

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/102-fix-issue-data-visibility`
**Files**: lib/redmine_ai_helper/assignment_suggestion.rb, lib/redmine_ai_helper/tools/vector_tools.rb, test/unit/tools/vector_tools_test.rb, test/unit/assignment_suggestion_test.rb
**Category**: error-handling
**Related**: CRF-069, CRF-073

## Feedback

The change made `generate_issue_data` and the content analyzer call Redmine's visibility methods. Two existing callers wrap that code in `rescue => e`: `AssignmentSuggestion#suggest_from_history` returned `{ available: true, suggestions: [] }` for every error and logged only the message, and `VectorTools` skipped (`next`) any similar issue whose data could not be built. A defect in the new code, or a viewer of the wrong type, would look like "no similar issues" or "no suggestions".

## Original Code

```ruby
rescue => e
  ai_helper_logger.error "History-based suggestion error: #{e.message}"
  { available: true, suggestions: [] }
```

```ruby
rescue => e
  ai_helper_logger.warn("Failed to generate issue data for issue #{result_issue_id}: #{e.message}")
  next
```

## Fix

`suggest_from_history` now rescues only `RubyLLM::Error` and `Faraday::Error`, logs the class and the issue id, and raises everything else. The per-result rescues in `VectorTools` are removed so the outer handlers (which log and re-raise) surface the error. The test that expected a failing issue to be dropped now expects the error to be raised; new tests cover the external-failure and the other-error cases. Not yet committed at the time of recording.

## Root Cause

Research R-004 listed the callers of `generate_issue_data` and noted that the new `ArgumentError` is not turned into a result by them, but only looked at the callers of the analyzer's own raise. It did not apply the AGENTS.md rule (CRF-069) to the callers of the other new code, `generate_issue_data` and `visible_journals_with_index`, so the existing catch-all rescues around them were not found.

## Prevention

When a change modifies a shared builder, grep every `rescue` between each caller and its entry point, not only around the new `raise`. Any `rescue => e` / `rescue StandardError` that turns an error into a result is narrowed to the external call's error classes or removed in the same change, and gets a test that raises a non-external error and expects it to propagate.

**Promoted to**: Not yet
