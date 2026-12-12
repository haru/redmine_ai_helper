# CRF-150: Docs said behaviour was unchanged and narrowed a library claim without checking

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run, comments)
**Feature**: branch `bugfix/101-openai-compatible-api-protocol`
**Files**: db/migrate/20261212000000_add_api_protocol_to_ai_helper_model_profiles.rb, docs/adr/084-let-openai-compatible-profiles-choose-api-protocol.md, wiki/pages/ruby-llm-2-1-migration.md, wiki/pages/prompt-caching.md, wiki/sources.md
**Category**: doc-comment
**Related**: CRF-005, CRF-007, CRF-148

## Feedback

- The migration comment, ADR-084 and a wiki page said existing profiles keep the same endpoint, although ADR-084 itself lists audio/realtime-named and search models that now go to `/responses`.
- The prompt-caching wiki said only Responses emits cache breakpoints; RubyLLM's Chat Completions protocol also does.
- New wiki claims cited no source row, and page frontmatter was not updated.

## Original Code

`# ... so their behaviour does not change.` and `(OpenAI / compatible profiles that chose Responses)`.

## Fix

Named the exception in all three places, restored both protocols in the caching note, registered S078 and updated `sources:`/`updated:`.

## Root Cause

The "unchanged" wording was written from the main case and not compared with the exception recorded in research R-005. The caching edit narrowed a library claim without reading `chat_completions/chat.rb`. `wiki/SCHEMA.md` source rules were not consulted.

## Prevention

Before writing "unchanged"/"same as before" in a comment, ADR or wiki page, grep the feature's research and ADR for listed exceptions and repeat them. Before narrowing a claim about a library to one mode, read the other mode's source. Every new wiki claim cites a registered source ID and updates the page's `sources:` and `updated:`.

**Promoted to**: Not yet
