# CRF-161: Send-failure tests could race the Langfuse gem's periodic flush thread

**Date**: 2026-12-14
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/103-langfuse-flush-failure`
**Files**: test/test_helper.rb
**Category**: test-gap
**Related**: None

## Feedback

The tests and code reviewers noted that `Langfuse::Client#initialize` starts a thread that calls `flush` every `flush_interval` (60 s). Tests queue events with `batch_size: 100` and assert one request and one log line after `wrapper.flush`; if the thread wakes in between, it drains the queue (the `Net::HTTP#request` stub applies to every thread), swallows the error, and the assertions fail intermittently.

## Original Code

`enable_langfuse` configured the client and stubbed `Net::HTTP#request`, leaving the singleton's `flush_thread` running.

## Fix

`enable_langfuse` runs `Langfuse::Client.instance.flush_thread&.kill&.join`; a test asserts the thread is no longer alive after the helper.

## Root Cause

The AI read the gem's synchronous send path for the production behaviour but did not consider the gem's own background thread when the test made the queue size the trigger of a send.

## Prevention

When a test relies on when a library sends, flushes or expires something, read the library's constructor for threads, timers and `at_exit` hooks, and stop or pin them in the test helper with a test that the helper did so.

**Promoted to**: Not yet
