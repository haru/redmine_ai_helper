# SF-063: Left the response-parsing errors of Net::HTTP out of the send-failure list

**Date**: 2026-12-14
**Feature**: specs/103-fix-langfuse-flush-failure (branch `bugfix/103-langfuse-flush-failure`)
**Artifact**: spec.md (Clarifications, Background, FR-002, Assumptions), research.md (R-002), contracts/langfuse-wrapper.md
**Category**: unconfirmed-assumption
**Related**: SF-062, SF-009, SF-053

## Feedback

A local review found that `Net::HTTP#request` raises `Net::HTTPBadResponse` (a status line or chunk that is not HTTP, measured with a server answering an SSH banner), `Net::HTTPHeaderSyntaxError` and `Zlib::Error` (a corrupt gzip body; `Net::HTTP::Post` asks for gzip) while it parses the response. All three are direct `StandardError` subclasses, not `Net::ProtocolError`, so the rescue let them through and the AI result was lost again. The user chose to add them to FR-002.

## What the AI Wrote

FR-002: "communication errors (`Net::OpenTimeout`, `Net::ReadTimeout`, `Net::WriteTimeout`, `SocketError`, `SystemCallError`, `OpenSSL::SSL::SSLError`, `IOError`, `Net::ProtocolError`)", presented as the complete list of what the gem's send can raise. Research R-002 said the list was measured.

## Correction

- A "Session 2026-12-14 (review)" clarification records the question and the answer.
- FR-002 gains "HTTP response parsing failures (`Net::HTTPBadResponse`, `Net::HTTPHeaderSyntaxError`, `Zlib::Error`)"; the Background names where each is raised.
- R-002 and the contract's `SEND_FAILURES` list the three classes with their source methods in `net/http/response.rb`.
- Background and Assumptions now also state that failures of the gem's periodic and `at_exit` flushes are not in the plugin log, and that a failed `at_exit` flush can make the exit status non-zero.

## Root Cause

After SF-062 the AI measured the failure modes of the request side (connect, write, read timeouts, malformed endpoints) but not the response side: a server that answers with something that is not valid HTTP, a broken header, a corrupt compressed body. It assumed every protocol-level error of `Net::HTTP` is a `Net::ProtocolError` and did not check the class hierarchy of the errors raised in `net/http/response.rb`.

## Prevention

When a spec lists the exceptions a rescue accepts from an HTTP call, grep the HTTP library's request and response code (for `Net::HTTP`: `net/http.rb` and `net/http/response.rb`) for every `raise`, print each raised class's ancestors, and either list the class or state why it is excluded; cover malformed responses (bad status line, bad header, bad chunk, corrupt compressed body), not only failures to connect, send or receive.

**Promoted to**: AGENTS.md
