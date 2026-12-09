# CRF-116: Access scope accepted any object that answers admin?

**Date**: 2026-12-08
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `090-fix-conversation-owner-check`
**Files**: app/models/ai_helper_conversation.rb
**Category**: edge-case
**Related**: CRF-009, CRF-050, CRF-055, CRF-089

## Feedback

`AiHelperConversation.visible(user)` did not check its argument. An unsaved `User` turns into `user_id IS NULL`, and a `Group` also answers `admin?`. No current caller passes either.

## Original Code

```ruby
scope :visible, ->(user) { user.admin? ? all : where(user: user) }
```

## Fix

The scope raises `ArgumentError` unless the argument is a saved `User`, with a test that drives the raise.

## Root Cause

The AI wrote the usual one-line Rails scope for the one caller it had, which always passes `User.current`. It did not apply the AGENTS.md rule from CRF-003 and CRF-009 (raise on an unexpected type) because the scope is neither a value object nor a union.

## Prevention

A scope or method that decides access from its argument raises `ArgumentError` unless the argument has the documented type and is saved.

**Promoted to**: Not yet
