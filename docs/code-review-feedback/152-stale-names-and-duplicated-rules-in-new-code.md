# CRF-152: A comment named a nonexistent method and the same rule was written in several places

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/101-openai-compatible-api-protocol`
**Files**: app/models/ai_helper_model_profile.rb, app/views/ai_helper_model_profiles/_show.html.erb, app/views/ai_helper_model_profiles/_form.html.erb, test/unit/models/ai_helper_model_profile_test.rb
**Category**: readability
**Related**: CRF-149

## Feedback

- A test comment referred to `api_protocol_errors`, which was renamed to `connection_test_errors`.
- The "applies to OpenAI-compatible" rule sat inline in the view, the attribute list was written twice in `connection_test_errors`, the form built its labels from a different mechanism than the detail view, and a second `connection_test_errors` call repeated messages.

## Original Code

`%i[max_tokens api_protocol]` written twice; `llm_type == LLM_OPENAI_COMPATIBLE` inline in the ERB.

## Fix

Added `CONNECTION_TEST_ATTRIBUTES`, `#api_protocol_applicable?`, `.api_protocol_label`, and `errors.clear` at the start of `connection_test_errors`; fixed the comment.

## Root Cause

A method was renamed during design and comments were not searched for the old name. Existing predicates (`base_uri_required?`) were not used as the model for the new rule.

## Prevention

After renaming a method, grep the repository for the old name. A per-type rule used by a view goes into a model predicate, like `base_uri_required?`, in the same change.

**Promoted to**: Not yet
