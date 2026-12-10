# CRF-138: Tests of the nil action passed even if the override answered by itself

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `095-fix-anonymous-access`
**Files**: test/unit/anonymous_user_patch_test.rb
**Category**: test-gap
**Related**: CRF-125

## Feedback

The anonymous answer for a `nil` action is false either way, so `return false if action.nil?` passed the unit and integration tests.

## Original Code

```ruby
assert_equal false, User.anonymous.allowed_to?(nil, nil, global: true)
```

## Fix

A test passes a context that only `User#allowed_to?` rejects and asserts its `ArgumentError` message.

## Root Cause

The test asserted the return value, which could not tell the override from the original method.

## Prevention

When an override delegates to `super` and both would return the same value, assert something only the original method does.

**Promoted to**: Not yet
