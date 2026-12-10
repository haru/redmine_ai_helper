# CRF-143: Activity URL tests missed the failure path through MCP and duplicated the MCP call

**Date**: 2026-12-10
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `097-fix-activity-event-url`
**Files**: test/unit/mcp/tool_adapter_test.rb, test/unit/tools/project_tools_test.rb, test/unit/tools/project_tools_binary_column_test.rb, test/test_helper.rb
**Category**: test-gap
**Related**: CRF-135, CRF-140

## Feedback

No test sent the new errors through an entry point; the `issue-closed` type and the sub-URI were untested; the MCP call, the schema lookup and the module setup were written out repeatedly, and tool classes were instantiated just to find one by name.

## Original Code

The same `call_ruby_tool` block appeared in two test files.

## Fix

Added `ProjectActivitiesMcpTestHelper` to test_helper.rb, a private schema lookup, and the missing tests. The binary column teardown now keeps each error's backtrace.

## Root Cause

The tests were written per task, each copying the previous one, without grepping for a second user of the same setup.

## Prevention

Before copying a test block into a second file, move it to test_helper.rb. Drive each new raise once through the entry point that reports it.

**Promoted to**: Not yet
