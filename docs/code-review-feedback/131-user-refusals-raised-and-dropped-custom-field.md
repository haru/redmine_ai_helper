# CRF-131: Issue write tools raised on user-caused refusals and silently dropped a custom field not enabled for the issue

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `093-fix-issue-update-visibility`
**Files**: lib/redmine_ai_helper/tools/issue_update_tools.rb, test/test_helper.rb, test/unit/tools/issue_update_tools_test.rb, test/unit/tools/issue_tools_test.rb, test/functional/ai_helper_mcp_controller_test.rb
**Category**: error-handling
**Related**: None

## Feedback

- Every refusal raised `RuntimeError`. In chat, RubyLLM does not rescue tool exceptions, so one refusal ended IssueWriteAgent's whole tool loop at `BaseAgent#dispatch`. The model never saw the "Allowed statuses" hint and could not retry.
- On MCP, the same refusal was logged at error level with a backtrace, like a system failure.
- A custom field that exists but is not enabled for the issue's tracker or project was dropped by `custom_field_values=` while the tool reported success.
- A refused `description` was copied whole into the message, the log and the response.

## Original Code

```ruby
raise("Permission denied: status #{requested["status_id"]} is not allowed for #{target}. ...")
custom_field = CustomField.find_by(id: field[:field_id])
next unless custom_field
```

## Fix

- Both tool bodies run inside `user_errors_as_result`, and every user-caused failure raises `BaseTools::UserError`, so callers get `{ error: }`. This was the user's decision after review; spec, research and contracts were updated.
- A custom field not in `available_custom_fields` returns an error.
- Refused string values are shortened to 100 characters.
- Tests use a shared `assert_tool_error`, and the MCP test asserts that no error-level log line is written.

## Root Cause

research.md kept `RuntimeError` to match the 091 checks. It deferred the user-error policy (the "ask before extending to existing tools" note) instead of raising the question during clarify, so the spec contradicted FR-003's intent: the caller should learn of a refusal. The custom-field skip was existing behaviour, listed under "do not change" without checking which ids it skipped.

## Prevention

When a spec adds refusals to an existing tool that still raises for user errors, ask during clarify whether the tool should move to `UserError` / `{ error: }`; do not settle it in research. When a contract keeps an existing "skip" branch, list which inputs reach it, and refuse any input that exists but would be dropped silently.

**Promoted to**: Not yet
