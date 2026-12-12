# CRF-151: Protocol tests did not pin the request host, the ignored case or the connection-test path

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run, tests)
**Feature**: branch `bugfix/101-openai-compatible-api-protocol`
**Files**: test/test_helper.rb, test/unit/llm_client/open_ai_compatible_provider_test.rb, test/unit/llm_client/open_ai_provider_test.rb, test/unit/llm_client/azure_open_ai_provider_test.rb, test/functional/ai_helper_model_profiles_controller_test.rb, test/javascript/settings/ai_helper_model_profile.test.js
**Category**: test-gap
**Related**: CRF-010, CRF-033

## Feedback

- `capture_http_requests` joined URLs onto the `base_uri` the test passed in, so a lost `openai_api_base` would not fail any test.
- No test showed a stored `chat_completions` is ignored on OpenAI/Azure profiles (FR-003).
- The connection test was tested only up to `provider_for_profile`, not to the request URL.
- Option label text, the Gemini hide case and the negative show-view search were weak.

## Original Code

URL assertions of the form `assert_equal ["#{base_uri}/responses"], requests.map { |r| r[:url] }` and a negative show test looking for one label spelling.

## Fix

Added an `openai_api_base` assertion, ignore-the-value tests for OpenAI and Azure, two end-to-end `test_connection` tests, label assertions, a gemini case, and a negative test that checks the region rendered and no option label appears.

## Root Cause

The helper's expected host came from the same variable as the code under test, so it could not catch a wrong host. Tests followed the spec's positive cases and did not drive each "must not apply" case with a value that would change behaviour.

## Prevention

When a test helper derives expected output from an input the test also supplies, add a test that asserts that input reaches the real object. A "value is ignored for type X" requirement gets a test that stores the non-default value on X. A setting reachable through a controller action gets one test from the action to the rendered request.

**Promoted to**: Not yet
