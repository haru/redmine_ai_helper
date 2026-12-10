# CRF-135: User tools tests missed the MCP refusal and visibility paths and a capture control

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `094-fix-list-users-sql`
**Files**: test/unit/tools/user_tools_test.rb, test/functional/ai_helper_mcp_controller_test.rb
**Category**: test-gap
**Related**: CRF-117, CRF-125

## Feedback

- The only MCP test ran as an administrator on success.
- `assert_refused` asserted that no SQL touched `users` without proving the capture sees such SQL.
- The default sort, the check order and the chat tool entry point were untested.

## Original Code

```ruby
assert_empty sqls.grep(/\busers\b/)
```

## Fix

Added non-admin MCP tests, a positive control, tests for default sort, check order and `RubyLLM::Tool#call`, and an operator expectation spelled out by hand.

## Root Cause

The AI tested the tool object directly and took the existing AGENTS.md rules on cross-layer tests and negative assertions as covered by one success test.

## Prevention

Next to every negative SQL assertion, add a test that the same capture finds the SQL on a successful call; for a permission change, drive it through MCP as a non-admin.

**Promoted to**: Not yet
