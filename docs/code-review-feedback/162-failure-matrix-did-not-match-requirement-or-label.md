# CRF-162: The failure matrix skipped FR-009 kinds for #chat and its label overstated where sends failed

**Date**: 2026-12-14
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/103-langfuse-flush-failure`
**Files**: test/unit/llm_langfuse_failure_test.rb
**Category**: test-gap
**Related**: CRF-099

## Feedback

The tests reviewer found that FR-009 requires every entry method to fail with each FR-002 kind, but `#chat` used only a 410 and `Net::OpenTimeout`. For the other 13 methods `FAILURE_POINTS` labelled `batch_size 1` "during the processing", although it always fails at the trace creation, so no mid-run failure (span creation) was tested for them.

## Original Code

```ruby
FAILURE_POINTS = { "during the processing" => 1, "at the final flush" => 100 }.freeze
{ "410" => :gone, "a connect timeout" => Net::OpenTimeout }.each do |label, response| # #chat
```

## Fix

`#chat` iterates the shared `FAILURES` (all four kinds). `FAILURE_POINTS` became "at the trace creation" (1), "at the span creation" (2) and "at the final flush" (100), and each case asserts the operation named in the log line.

## Root Cause

The `#chat` cases were written first with their own matrix and not revisited when `FAILURES` was introduced for the other methods. The label described the intent, not what `batch_size 1` does; nothing asserted which operation failed.

## Prevention

When a test table is named after a requirement or a situation ("during the processing"), assert the observable that proves it (here the failed operation in the log), and check every requirement's "each X for every Y" against the table for every Y.

**Promoted to**: Not yet
