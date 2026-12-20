# CRF-164: The Langfuse test helper needed manual teardown in every caller and accepted any class

**Date**: 2026-12-14
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/103-langfuse-flush-failure`
**Files**: test/test_helper.rb, test/unit/llm_langfuse_failure_test.rb, test/unit/langfuse_util/langfuse_wrapper_test.rb and five other test files
**Category**: readability
**Related**: CRF-075, CRF-127

## Feedback

- Seven places had to call `restore_langfuse` from `teardown` or `ensure`; a test that forgot it would leak `batch_size` and queued events.
- `stub_langfuse_http` matched `when Exception, Class`, so any class was accepted; its `else raise` branch had no test.
- `ErrorLog` defined unused `debug`/`info`/`warn` no-ops that would swallow unexpected calls.
- `ENTRY_METHODS` rows were positional 5-element arrays with lambdas taking the test as `t` (needing `attr_reader :llm`).
- The test's `OPERATIONS` copy was never compared with `Wrapper::OPERATIONS`.

## Fix

`LangfuseSendFailures.included` registers `teardown(:restore_langfuse)` and the manual calls were removed; non-exception classes raise `ArgumentError` (tests for both branches); the unused logger methods were removed; rows became `EntryMethod` structs called with `instance_exec`; a test asserts the operations lists are equal.

## Root Cause

The helper was grown test by test; cleanup was added at each call site instead of in the helper, and the helper's inputs were not validated because every caller passed valid values.

## Prevention

A shared test helper that changes global state registers its own teardown when included, and rejects inputs outside the types it documents, with a test for each rejection.

**Promoted to**: AGENTS.md
