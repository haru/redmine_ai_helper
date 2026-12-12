---
title: Model Profile max_tokens Is Sent as the Output Cap
type: decision
sources: [S076, S078]
updated: 2026-12-12
---

# Model Profile max_tokens Is Sent as the Output Cap

The profile's `max_tokens` never reached the LLM after the RubyLLM migration, while Langfuse recorded it as if
it had (ADR-083, issue #589). The column had no validation either, so non-numeric input was saved as 0 (S076).

## Decision

- `BaseProvider#max_tokens` returns the profile's value only when it is a positive integer, else nil. A stored
  0 or less is not rewritten by a migration; it counts as no cap and a warning naming the profile id is logged
  (S076).
- Each `create_chat` calls `configure_chat`, which calls `apply_max_tokens` →
  `RubyLLM::Chat#with_max_output_tokens`, and nothing when nil. No default is filled in and the value is not
  adjusted. The cap is forwarded on every request, so it also applies inside tool loops (S076).
- Langfuse reads the same `provider.max_tokens`, so it records the cap actually set, or nil (S076).
- Saving accepts blank or a positive integer (`numericality`, `only_integer`, `greater_than: 0`, `allow_nil`).
  Numericality checks the raw input, so `"12abc"` and `"1.9"` are rejected (S076).
- The connection test runs the same validators through
  `AiHelperModelProfile#connection_test_errors` — the `max_tokens` and
  `api_protocol` validators — before calling the LLM and answers 422 with the
  save-time messages. `valid?` is not used: it rewrites temperature for GPT-5
  and runs the other validations (S076, ADR-084).
- The profile form trims whitespace around this field on submit and before the connection test, because
  `" 1024 "` is rejected on the server (S076).

## Gotchas

- RubyLLM names the request field per provider: OpenAI uses `max_output_tokens`; OpenAI-compatible uses
  `max_output_tokens` (Responses) or `max_completion_tokens` (Chat Completions choice, ADR-084, S078), Azure Chat Completions
  `max_completion_tokens`, Azure gpt-5.4+ `max_output_tokens`, Gemini
  `generationConfig.maxOutputTokens`. The original spec assumed OpenAI-compatible sent `max_tokens`; it was
  corrected (S076).
- Anthropic always sends `max_tokens`: the model's registered output limit, or 4096 when unknown (S076).
- `connection_test_errors` skips validator conditions (`if:`, `unless:`, `on:`), so tests pin that the
  `max_tokens` and `api_protocol` validators have none (S076, ADR-084).
- A profile that already holds 0 or less cannot be saved or copied until the field is blank or positive (S076).
- No upper bound is validated; a value above the 4-byte integer range is not caught by the validation (S076).
- The Japanese message for a non-integer value is English, because Redmine's `ja.yml` lacks `not_an_integer`;
  the plugin locale was left unchanged (S076).

## Alternatives rejected

- `with_params(max_tokens: ...)`: bypasses RubyLLM's per-provider field names (S076).
- `RubyLLM::Configuration`: it has no output cap setting (S076).
- A default when blank: models that reject the field would stop working (S076).
- Replacing an invalid value with nil in the connection test: it would succeed with a value that cannot be
  saved (S076).
- Stripping whitespace on the server: it would change how input that bypasses the form is treated (S076).
- Keeping `AiHelperSetting#max_tokens`: it duplicated the rule and only read the default profile; removed
  (S076).

## Related

[LLM Provider Layer](./llm-provider-layer.md) ·
[Model Profile Temperature Is Optional](./model-profile-optional-temperature.md)
