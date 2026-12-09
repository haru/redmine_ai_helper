# CRF-119: The scoped lookup was written twice and an existing factory was not used

**Date**: 2026-12-08
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `090-fix-conversation-owner-check`
**Files**: app/controllers/ai_helper_controller.rb, test/functional/ai_helper_controller_test.rb, test/integration/ai_helper_conversation_access_test.rb
**Category**: readability
**Related**: CRF-012, CRF-031

## Feedback

Both branches of `conversation` repeated the same access-checked lookup, and the tests built conversations with `create!` although `factory :ai_helper_conversation` exists.

## Original Code

```ruby
if request.delete?
  conversation = AiHelperConversation.visible(@user).find(params[:conversation_id])
  # ...
end
@conversation = AiHelperConversation.visible(@user).find(params[:conversation_id])
```

## Fix

One lookup before the branch; the tests use the factory.

## Root Cause

The AI replaced each existing `find` in place and wrote test setup without reading `test/model_factory.rb`.

## Prevention

Read `test/model_factory.rb` before creating records in a test, and write an access-checked lookup once per action.

**Promoted to**: Not yet
