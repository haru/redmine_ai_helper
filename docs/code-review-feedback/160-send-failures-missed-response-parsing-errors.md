# CRF-160: SEND_FAILURES missed the response-parsing errors of Net::HTTP

**Date**: 2026-12-14
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/103-langfuse-flush-failure`
**Files**: lib/redmine_ai_helper/langfuse_util/langfuse_wrapper.rb
**Category**: error-handling
**Related**: CRF-113

## Feedback

The errors and comments reviewers found that `Net::HTTP#request` raises `Net::HTTPBadResponse` (wrong status line, wrong chunk size line; measured), `Net::HTTPHeaderSyntaxError` and `Zlib::Error` (corrupt gzip body; the request sends `Accept-Encoding: gzip`) while parsing the response. They are direct `StandardError` subclasses, so `#record` let them through and the AI result was lost, the bug the branch fixes.

## Original Code

```ruby
SEND_FAILURES = [
  Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout,
  SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError,
  Net::ProtocolError, JSON::ParserError, URI::InvalidURIError
].freeze
```

## Fix

Added `Net::HTTPBadResponse`, `Net::HTTPHeaderSyntaxError` and `Zlib::Error` (with `require "zlib"`) and a comment saying they are not `Net::ProtocolError` subclasses; one test per class failing at `Net::HTTP#request` (red first). Spec FR-002, research R-002 and ADR-086 updated together (SF-063).

## Root Cause

The list was built from the request-side failure modes that were measured (timeouts, endpoints). The AI assumed every protocol error of `Net::HTTP` inherits from `Net::ProtocolError` and did not read the `raise` sites in `net/http/response.rb`.

## Prevention

When a rescue lists the classes an HTTP library call can raise, grep the library's request and response code for every `raise`, print each class's ancestors, and list it or document why it is excluded; include malformed responses, not only connect/send/receive failures.

**Promoted to**: AGENTS.md
