# SF-056: Stated the request field name for OpenAI-compatible without checking which protocol it uses

**Date**: 2026-12-11
**Feature**: specs/099-send-configured-max-tokens (branch `bugfix/099-send-configured-max-tokens`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-009

## Feedback

During `/speckit-plan`, rendering the request payload through RubyLLM showed that OpenAI-compatible profiles send the output cap as `max_output_tokens`, not `max_tokens`. The AI reported the mismatch and the user answered: "Fix the spec."

## What the AI Wrote

In the "current code" section and User Story 1, scenario 1:

> それ以外の Chat Completions(OpenAI 互換エンドポイントを含む): `max_tokens`

> **Given** OpenAI 互換のプロファイルに MAXトークン数 1024 を設定している … **Then** LLM へのリクエストに上限 1024 が `max_tokens` として入る。

(Other Chat Completions providers, including OpenAI-compatible endpoints, send `max_tokens`; scenario 1 expects `max_tokens` in the request.)

## Correction

- The "current code" section now says OpenAI and OpenAI-compatible profiles use the Responses API (ADR-049) and send `max_output_tokens`; Azure OpenAI sends `max_completion_tokens` for Chat Completions deployments and `max_output_tokens` for Responses deployments.
- User Story 1, scenario 1 now expects `max_output_tokens`.
- Recorded in the Clarifications section (planning session).

## Root Cause

The AI read `protocols/chat_completions/chat.rb#max_output_tokens_field` in the RubyLLM gem and assumed an OpenAI-compatible endpoint goes through Chat Completions, because such endpoints are usually described as "OpenAI Chat Completions compatible". It did not trace which protocol RubyLLM actually selects for the plugin's `:openai` provider (`Provider#resolve_protocol` → `OpenAI#protocol_for` → default `:responses`), and did not read ADR-049, which states that OpenAI-compatible profiles get the Responses API. The claim was cited as "confirmed in the gem source", so the gap was not noticed until the payload was rendered during planning.

## Prevention

When a spec states what a request contains for each provider (field names, headers, endpoints), obtain it by building the chat through the plugin's own provider code and rendering the payload (or reading the protocol-selection code for that provider), and check the ADRs that decided the provider's protocol. Do not infer it from one protocol's source file.

**Promoted to**: Not yet
