# CRF-141: A routing error message carried the records the change was meant to keep out

**Date**: 2026-12-10
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `097-fix-activity-event-url`
**Files**: lib/redmine_ai_helper/tools/project_tools.rb
**Category**: security
**Related**: CRF-014, SF-031

## Feedback

`url_for` raises `UrlGenerationError` with a message that inspects the whole routing Hash. With records in the Hash, their columns reached the LLM, MCP clients and the log. The message also did not name the activity.

## Original Code

```ruby
when Hash then url_for(value.merge(only_path: true))
```

## Fix

Only that error class is rescued around `url_for` and raised again with the event class, ID, event type and Hash keys, with `cause: nil`. The `ArgumentError` message also names the event type. Tests cover the method and the MCP entry point.

## Root Cause

The success path was checked for record leaks, but the text of the exception that was deliberately let through was never read. The routing error was tried once only to learn its class.

## Prevention

When a change keeps data out of a result, read the message of every exception raised on the same data and assert in a test that it does not carry that data (`full_message`, including the cause).

**Promoted to**: Not yet
