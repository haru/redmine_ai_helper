# CRF-148: The Anthropic max_tokens sent without a cap was called a library default

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: docs/adr/083-send-profile-max-tokens-only-when-positive.md, wiki/pages/llm-provider-layer.md, lib/redmine_ai_helper/llm_client/base_provider.rb
**Category**: doc-comment
**Related**: CRF-011, CRF-129

## Feedback

"RubyLLM's default" hid that the model's registered output limit is sent, and 4096 only when the registry has none.

## Original Code

"Anthropic requests still carry RubyLLM's default `max_tokens`".

## Fix

Reworded the ADR, wiki and comment.

## Root Cause

The library behaviour was summarised instead of copied from the expression that builds the field.

## Prevention

When documenting a value a library fills in, state each source in its fallback order.

**Promoted to**: AGENTS.md
