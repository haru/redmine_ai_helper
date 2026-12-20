# CRF-163: README, ADR and comments overstated what the Langfuse send-failure handling covers

**Date**: 2026-12-14
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/103-langfuse-flush-failure`
**Files**: README.md, docs/adr/086-langfuse-send-failures-do-not-fail-ai-requests.md, lib/redmine_ai_helper/langfuse_util/langfuse_wrapper.rb
**Category**: doc-comment
**Related**: CRF-150, CRF-113

## Feedback

- README said every failure "is written to the plugin log"; the gem's periodic and `at_exit` flushes send outside `#record`, their failures never reach the plugin log, and a failed `at_exit` flush raises out of the hook (non-zero exit status). ADR-086 did not say so either.
- The class comment said a send failure "never changes the result", although unlisted errors (`ArgumentError`, `JSON::GeneratorError`) still propagate by design.
- The `rescue RuntimeError` comment called every other subclass a program error (`Timeout::Error` is not); `current_span` documented `[Span]` instead of `[SpanWrapper, nil]`; `spans.pop unless @failed` had no reason; `#record` lacked `@api private` and the `LocalJumpError` case; the `OPERATIONS` comment was ungrammatical.

## Fix

Each statement was narrowed to its scope; README and ADR-086 gained the background/`at_exit` behaviour; the comments and YARD tags above were corrected, and `API_ERROR_PREFIX` names the gem version it was checked against.

## Root Cause

The docs described the path the change guards (sends inside `#record`) as if it were every send the gem makes. The AGENTS.md rule to state guarantees with their actual scope was not checked against the gem's other send paths.

## Prevention

Before writing "never", "always" or "every failure" about a library's behaviour, list every code path of the library that performs the action (threads, hooks, retries) and name in the sentence which of them the guarantee covers.

**Promoted to**: AGENTS.md
