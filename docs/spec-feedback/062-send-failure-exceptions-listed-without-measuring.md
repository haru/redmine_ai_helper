# SF-062: Listed the send-failure exceptions without measuring what Net::HTTP and URI raise

**Date**: 2026-12-14
**Feature**: specs/103-fix-langfuse-flush-failure (branch `bugfix/103-langfuse-flush-failure`)
**Artifact**: spec.md (Background, FR-002, Edge Cases, Assumptions)
**Category**: unconfirmed-assumption
**Related**: SF-009, SF-053

## Feedback

During `/speckit-plan` the AI measured the exceptions the Langfuse gem's send path raises and asked the user about three cases the spec did not cover. The user chose: add `Net::WriteTimeout` to the rescued list; do not rescue the `ArgumentError` a scheme-less endpoint causes, and state it in the spec; keep `JSON::GeneratorError` out of scope.

## What the AI Wrote

- FR-002: communication errors were "`Net::OpenTimeout`, `Net::ReadTimeout`, `SocketError`, `SystemCallError`, `OpenSSL::SSL::SSLError`, `IOError`, `Net::ProtocolError`" (no `Net::WriteTimeout`, although `Net::HTTP` sets `write_timeout` 60 by default).
- Edge case "設定値の誤り" (misconfiguration): "If the Langfuse endpoint URL is invalid (`URI::InvalidURIError`), rescue it as a send failure", implying every malformed endpoint raises `URI::InvalidURIError`.
- Nothing about `JSON::GeneratorError`, raised by `{ batch: events }.to_json` in `ApiClient#ingest` for invalid UTF-8.

## Correction

- `Net::WriteTimeout` added to FR-002 and the Background list.
- The edge case now says a scheme-less endpoint (`localhost:3000`) makes `Net::HTTP::Post.new(uri.path)` raise `ArgumentError, "no HTTP request path given"` (`uri.path` is nil), which is not rescued and surfaces as before.
- Assumptions now state `JSON::GeneratorError` is out of scope and not rescued.
- The three answers are recorded under Clarifications "Session 2026-12-14 (plan)".

## Root Cause

The AI read `ApiClient#ingest` and listed the exceptions it could name from memory for `Net::HTTP#request` and `URI.parse`. It did not run the calls with each failure and misconfiguration input (timeouts, a URL with a space, a URL without a scheme, a host-only string, invalid UTF-8 in the body) to see which classes actually come out, and so it missed a timeout class and wrongly generalized "invalid URL" to one exception class.

## Prevention

When a spec lists the exception classes a rescue accepts from an external call, run the call (or the library's constructors it uses) for each failure mode and each malformed config value the spec names, record the class each one raises, and ask the user about every class that is raised but not in the list.

**Promoted to**: Not yet
