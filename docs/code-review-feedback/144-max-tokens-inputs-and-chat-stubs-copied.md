# CRF-144: Invalid max_tokens inputs and provider chat stubs were copied across tests

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: test/test_helper.rb, test/unit/models/ai_helper_model_profile_test.rb, test/functional/ai_helper_model_profiles_controller_test.rb, test/unit/llm_client/*_provider_test.rb
**Category**: readability
**Related**: CRF-140, CRF-143, CRF-136

## Feedback

The list of invalid inputs was written in two test files, and the context/chat mock setup and the tested-profile capture were repeated many times. Two mock tests per provider repeated what the payload tests already checked.

## Original Code

`[ "0", "-5", "1.9", "abc", "12abc" ]` appeared in the model test and the controller test.

## Fix

Added `INVALID_MAX_TOKENS_INPUTS` and `stub_provider_chat` to test_helper.rb, a `capture_tested_profile` helper, and removed the redundant tests.

## Root Cause

Each new test was copied from its neighbour without searching for a second user of the same list or setup, although AGENTS.md already requires it.

## Prevention

Before writing a literal list or mock setup in a test, grep the test directory; a second use goes into test_helper.rb.

**Promoted to**: AGENTS.md
