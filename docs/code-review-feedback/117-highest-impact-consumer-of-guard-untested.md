# CRF-117: The LLM call was not tested behind the new session guard

**Date**: 2026-12-08
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `090-fix-conversation-owner-check`
**Files**: test/functional/ai_helper_controller_test.rb
**Category**: test-gap
**Related**: CRF-051

## Feedback

The guard in `find_conversation` was tested through `reload` and `chat`, not through `call_llm`, which sends the conversation history to the LLM. Another test set up its precondition with an empty `rescue`, so it also passed when the load was accepted.

## Original Code

```ruby
begin
  get :conversation, params: { ... }
rescue ActiveRecord::RecordNotFound
end
```

## Fix

Added a `call_llm` test that fails when the guard is removed, and replaced the empty `rescue` with `assert_raises`.

## Root Cause

The AI picked the callers that were easiest to assert on and treated the shared `before_action` as covering the rest.

## Prevention

When a shared guard protects data, test the consumer that sends the data outside the application. A test never sets up a precondition with an empty `rescue`; use `assert_raises`.

**Promoted to**: Not yet
