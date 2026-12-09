# CRF-133: User tools accepted arguments that widened the result or raised

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `094-fix-list-users-sql`
**Files**: lib/redmine_ai_helper/tools/user_tools.rb
**Category**: edge-case
**Related**: CRF-124

## Feedback

- Unknown keys in `query`, `sort` and `date_fields[]` were ignored, so a mistyped filter returned the whole list.
- A `limit` of `10**30` passed validation and raised `ActiveRecord::StatementInvalid`.
- A blank `find_user` name returned every visible user.

## Original Code

```ruby
return limit if limit.is_a?(Integer) && limit.positive?
```

## Fix

Undeclared keys are refused (`validate_keys!`), `limit` is bounded by `MAX_LIMIT`, and a blank name is refused.

## Root Cause

The AI validated the values of the declared keys only, and checked type and sign without asking what the largest or emptiest accepted value does.

## Prevention

When validating tool arguments, refuse undeclared keys, and give every number an upper bound and every search string a non-blank check.

**Promoted to**: Not yet
