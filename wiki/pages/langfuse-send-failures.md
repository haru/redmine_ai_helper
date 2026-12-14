---
title: Langfuse Send Failures
type: decision
sources: [S080]
updated: 2026-12-14
---

# Langfuse Send Failures

[ADR-086](../../docs/adr/086-langfuse-send-failures-do-not-fail-ai-requests.md)
(issue #607): a failed Langfuse send must not replace or discard an AI result,
because observability must not change what the user receives (S080).

## Why it happened

Without Sidekiq the `langfuse` gem (0.1.1) sends synchronously. Every `trace`,
`span`, `update_span`, `generation` and `update_generation` call sends the
queue once it reaches `batch_size`, `flush` sends the rest, and
`ApiClient#ingest` re-raises any error (S080).

## Decision

- Every gem call runs inside `LangfuseWrapper#record(operation)`, whose block
  holds only that call. Span and generation wrappers go through their owning
  wrapper, so `Llm` methods and agents are unchanged (S080).
- The first failure writes one error line (operation, trace id, exception) and
  stops recording for that wrapper, which lives for one entry-method call. The
  next AI processing tries again (S080).
- If trace creation itself fails, the log says the trace id is unavailable (S080).

## Which exceptions are rescued

- Network and I/O: open/read/write timeouts, `SocketError`, `SystemCallError`,
  `OpenSSL::SSL::SSLError`, `IOError`, `Net::ProtocolError`,
  `JSON::ParserError`, `URI::InvalidURIError` (S080).
- Response parsing: `Net::HTTPBadResponse`, `Net::HTTPHeaderSyntaxError`,
  `Zlib::Error`. These are **not** `Net::ProtocolError` subclasses (S080).
- Non-2xx: the gem raises a bare `RuntimeError`, matched by exact class and
  the `"API error: "` prefix. A gem upgrade can change that message (S080).

Not rescued: a `localhost:3000` endpoint without scheme (`ArgumentError`),
invalid UTF-8 (`JSON::GeneratorError`), and program errors. A host-only
endpoint such as `langfuse.example.com` raises `ECONNREFUSED`, so it *is*
treated as a send failure (S080).

## Outside the guard

- The client is a singleton with one queue for all threads. A failed send can
  drop another request's events; that request keeps recording (S080).
- The gem's periodic flush thread (`flush_interval`, 60 s) rescues its own
  failures and logs them only with `debug`, so nothing reaches the plugin
  log (S080).
- A failing `at_exit` flush raises out of the hook and can make the gateway or
  a rake task exit non-zero (S080).

## Testing gotcha

Tests use the real client and stub `Net::HTTP#request`, so the gem's own error
path runs. The `enable_langfuse` helper (`test/test_helper.rb`) kills the
periodic flush thread, which could otherwise drain the queue mid-test (S080).

## Rejected alternatives

- Rescue around `flush` in each `Llm` method: misses sends made mid-processing (S080).
- `rescue StandardError`, or `RuntimeError` by class (catches `FrozenError` and
  `Timeout::Error`): hides program errors (S080).
- A class-level or thread-local "failed" flag: carries the failure into the
  next processing (S080).
- Making `enabled?` false: tests stub it, which would hide the flag (S080).

## Related

- [Multi-Agent Architecture](./multi-agent-architecture.md) · [BaseAgent LLM Calls](./base-agent-llm-calls.md) · [Chat Channel Gateway Operations](./chat-channel-gateway-operations.md)
