# CRF-153: A select fixture lacked the option a test assigned, so the case checked nothing

**Date**: 2026-12-12
**Source**: GitHub Copilot (PR #603)
**Feature**: branch `bugfix/101-openai-compatible-api-protocol` / PR #603
**Files**: test/javascript/settings/ai_helper_model_profile.test.js
**Category**: test-gap
**Related**: CRF-151

## Feedback

The `gemini` iteration of the "hides the API protocol field on load" test did not select Gemini. `addFormMarkup()` created only the OpenAI, compatible, Azure and Anthropic options, so assigning `"gemini"` left the select value as `""`. The field is hidden for `""` too, so the case passed even if Gemini wrongly showed the protocol field. (https://github.com/haru/redmine_ai_helper/pull/603#discussion_r4896109800)

## Original Code

```js
it.each(["openai", "azure_openai", "anthropic", "gemini"])(..., async (llmType) => {
  llmTypeSelect.value = llmType;
  ...
  expect(apiProtocolElement.style.display).toBe("none");
```

## Fix

Added a `gemini` option to the fixture and an `expect(llmTypeSelect.value).toBe(llmType)` before `initForm()`. With the visibility rule forced to always show, the gemini case now fails (verified by temporarily changing the guard). Not yet committed at the time of recording.

## Root Cause

CRF-151 added the gemini case to an existing `it.each` list without checking that the shared fixture could represent it. The expected result ("hidden") is also the result for an unselected select, so the test could not tell a real selection from an empty one.

## Prevention

A test that assigns a value to a `<select>` asserts the value was accepted (`expect(select.value).toBe(value)`) before acting, and adding a value to a parameterised list means checking the fixture has a matching option. When the expected outcome is also what an empty or unknown state produces, the test must prove the state it claims to set.

**Promoted to**: Not yet
