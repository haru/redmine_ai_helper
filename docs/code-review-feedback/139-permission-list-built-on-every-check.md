# CRF-139: Permission check built a filtered permission list on every call

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `095-fix-anonymous-access`
**Files**: lib/redmine_ai_helper/util/permission_checker.rb
**Category**: performance
**Related**: None

## Feedback

`ai_helper_action?` ran `permissions.select` for each check, and one anonymous page runs many.

## Original Code

```ruby
permissions = Redmine::AccessControl.permissions.select { |p| p.project_module == :ai_helper }
```

## Fix

The module condition moved into `any?`, so no list is built and nothing has to be cached.

## Root Cause

The code was written as filter-then-search for reading ease without considering that it overrides a method called many times per request.

## Prevention

Inside a method on a per-request hot path, combine the filter and the search in one `any?` instead of building an intermediate array.

**Promoted to**: Not yet
