# CRF-118: Access rule change left the cause, the action comment and a translation out

**Date**: 2026-12-08
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `090-fix-conversation-owner-check`
**Files**: app/controllers/ai_helper_controller.rb, docs/adr/076-conversation-access-owner-scope.md, docs/spec-feedback/048-admin-excluded-from-access-unlike-redmine.md
**Category**: doc-comment
**Related**: CRF-032

## Feedback

ADR-076 did not say what was wrong before the decision, the `conversation` action comment did not mention the new restriction, and SF-048 quoted Japanese text without a translation.

## Original Code

```ruby
# Load the specified conversation
# If the request is a delete request, delete the conversation
```

## Fix

Added the cause to the ADR Context, the restriction to the action comment and an English translation to SF-048.

## Root Cause

The AI updated the comment next to the rule (`find_conversation`) but not the one on the action that uses it. It kept the ADR cause vague while avoiding advisory details, and copied the Japanese quoting of earlier spec-feedback entries.

## Prevention

When a change restricts an action, update that action's comment in the same edit. An ADR states the cause in one neutral sentence even when the details stay private.

**Promoted to**: Not yet
