# CRF-166: E2E assertions and recorder checks could pass without the behaviour they claim to verify

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run: tests, types)
**Feature**: branch `feature/105-playwright-e2e-tests`
**Files**: e2e/support/scenarios/assignee_suggestion.js, issue_reply.js, custom_command.js, e2e/lib/llm_calls.js, e2e/server/llm_call_recorder.rb, e2e/support/*.js
**Category**: test-gap
**Related**: CRF-051 (guard test with guard removed, AGENTS.md), CRF-053, CRF-060, CRF-010

## Feedback

- #6 asserted `.first()` category, which is the LLM-free workload one; an unparsable LLM result still passed.
- #4 counted LLM calls while the stream was still running (the call is recorded when `complete` returns).
- #2 did not distinguish a custom command from plain chat.
- `countCalls` ignored the provider and treated any status other than "error" as success; `parseCalls` counted line numbers after dropping blank lines.
- The Ruby recorder, half of a two-language record format, had no test; many raising guards in `support/` had none.

## Original Code

```js
await expect(userPage.locator(".ai-helper-suggest-assignee-category").first()).toBeVisible(...)
await expectAnswer(userPage.locator("#ai-helper-streaming-reply"));
if (call.status === "error") { ... } else if (call.model === config.baseModel) { ... }
```

## Fix

Assertions target the element only the LLM path produces and a completion marker (`.ai-helper-reply-apply-btn`); the command suggestion list proves command lookup; `countCalls` branches on `ok`/`error` with a raising default and compares the provider; a Ruby test and a shared fixture (`harness/fixtures/llm_calls.jsonl`) cover both sides of the record format; guards got harness tests and were checked by removing them.

## Root Cause

The scenarios were written to the contract's wording ("a result is visible") without asking which element is rendered by non-LLM code, or when the evidence being counted is written. The two-language rule and the guard-removal check in AGENTS.md were not applied to the E2E harness.

## Prevention

For every E2E assertion, name the element or record that only the feature under test can produce and the event that completes it; if a non-LLM path renders a sibling, assert on the LLM-only one. Read counters only after a completion marker. A format written by Ruby and read by JS gets one shared fixture tested from both sides, and a union-valued field (status) is switched exhaustively with a raising default.

**Promoted to**: Not yet
