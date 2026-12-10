# CRF-134: Tool descriptions and YARD did not match what the user tools do

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `094-fix-list-users-sql`
**Files**: lib/redmine_ai_helper/tools/user_tools.rb
**Category**: doc-comment
**Related**: None

## Feedback

- `list_users` claimed to return users who logged in within the past year.
- The `status` description did not say that two values are for administrators.
- `@return` tags omitted the `{ error: }` shape, and private helpers lacked `@param`.

## Original Code

```ruby
define_function :list_users, description: "Returns a list of all users who have logged in within the past year. ..."
```

## Fix

Descriptions and YARD now state the real filter, the administrator-only statuses and both result shapes.

## Root Cause

The contract said the tool schema does not change, and the AI left the descriptions unread while changing the behaviour they describe.

## Prevention

When a change alters which records a tool returns or which values it accepts, re-read the tool's description and property descriptions and update them in the same change.

**Promoted to**: Not yet
