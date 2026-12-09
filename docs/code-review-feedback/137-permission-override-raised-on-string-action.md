# CRF-137: Permission override raised on a String action that Redmine answers false for

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `095-fix-anonymous-access`
**Files**: lib/redmine_ai_helper/anonymous_user_patch.rb
**Category**: edge-case
**Related**: None (spec side: SF-052)

## Feedback

`AnonymousUser#allowed_to?` raised `ArgumentError` for a String, while `User#allowed_to?` returns false. Another plugin passing a String would get a 500 for anonymous visitors only.

## Original Code

```ruby
return super if action.nil?
return false if PermissionChecker.ai_helper_action?(action)
```

## Fix

`ai_helper_action?` is asked only for a Symbol or a Hash; everything else goes to `super`. ADR-081, the contract, research.md and the wiki say so.

## Root Cause

SF-052 was fixed by excluding only `nil`, the one value that had failed, instead of comparing every input type the overridden method accepts. The strict type check meant for the plugin's own helper leaked into a Redmine method.

## Prevention

An override of a framework method accepts every input the original accepts: pass the types the override does not handle to `super`, and never let them reach a helper that raises.

**Promoted to**: Not yet
