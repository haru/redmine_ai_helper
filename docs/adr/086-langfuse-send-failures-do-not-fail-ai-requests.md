# ADR-086: Langfuse send failures do not fail AI requests

**Date**: 2026-12-14
**Status**: Accepted

## Context

Without Sidekiq the `langfuse` gem sends synchronously: every `trace`, `span`,
`update_span`, `generation` and `update_generation` call sends the queue when it
reaches `batch_size`, `flush` sends what is left, and `ApiClient#ingest`
re-raises any error. The error left `LangfuseWrapper`, reached the entry
methods of `RedmineAiHelper::Llm` and replaced or discarded an AI result that
had already been generated (issue #607). Observability must not change what the
user receives.

## Decision

- Every gem call of `LangfuseWrapper`, `SpanWrapper` and `GenerationWrapper`
  runs inside `LangfuseWrapper#record(operation)`. The block holds only the gem
  call.
- `record` rescues only the send failures:
  - `Net::OpenTimeout`, `Net::ReadTimeout`, `Net::WriteTimeout`, `SocketError`,
    `SystemCallError`, `OpenSSL::SSL::SSLError`, `IOError`,
    `Net::ProtocolError`, `JSON::ParserError`, `URI::InvalidURIError`
  - the non-2xx error, matched as an exception whose class is exactly
    `RuntimeError` and whose message starts with `"API error: "`
- The first failure writes one error line with the operation, the trace id and
  the error, and stops recording for that wrapper, which lives as long as one
  entry-method call. The next AI processing tries again.

A scheme-less endpoint (`localhost:3000`, an `ArgumentError`) and invalid UTF-8
in the sent data (`JSON::GeneratorError`) are not rescued and surface as before.

## Consequences

- A Langfuse outage no longer changes chat answers, summaries, reports or
  completions, and one AI processing waits for at most one failed send.
- Traces can be incomplete: the events of a failed send are not sent again, and
  nothing is recorded after the failure.
- `Langfuse::Client` is a singleton with one queue for all threads. A send
  started by one request can carry events of another; if it fails, the sending
  request logs its own trace id and stops, and the other request's events in
  that batch are lost while it keeps recording.
- The non-2xx match depends on the gem's error message. A gem upgrade that
  changes it makes the error surface again, which the tests detect because they
  fail the send at `Net::HTTP#request` and run the gem's own error path.

## Alternatives Considered

- **Rescue around `langfuse.flush` in each `Llm` entry method** (the proposal in
  issue #607): leaves the sends made during the processing (spans, generations)
  unguarded.
- **`rescue StandardError`**: hides program errors.
- **`rescue RuntimeError` by class**: also catches `FrozenError` and every
  `Timeout::Error`.
- **A class-level or thread-local "failed" flag**: carries the failure into the
  next AI processing.
- **Making `enabled?` false after a failure**: tests stub `enabled?`, and the
  stub would hide the flag.
