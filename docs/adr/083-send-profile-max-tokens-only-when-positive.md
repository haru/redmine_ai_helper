# ADR-083: Send the model profile's max_tokens only when it is a positive integer

**Date**: 2026-12-11
**Status**: Accepted

## Context

The model profile has a `max_tokens` field. Since the migration to RubyLLM, none
of the three `create_chat` implementations set it on the chat, so the limit an
administrator entered never reached the LLM, while Langfuse recorded it as if it
had (issue #589). The column had no validation, so a non-numeric input was saved
as 0. Some models reject the field altogether.

## Decision

- `BaseProvider#max_tokens` returns the profile's value only when it is a
  positive integer, and nil otherwise.
- Every `create_chat` sets it per chat with
  `RubyLLM::Chat#with_max_output_tokens`, and sets nothing when it is nil. No
  default is filled in and the value is not adjusted. RubyLLM names the request
  field for each provider.
- Langfuse reads the same method, so it records the cap that was set, or nothing.
- Saving a profile accepts only blank or a positive integer. The connection test
  runs the same validator before calling the LLM. The profile form trims
  whitespace around this field.
- Stored values of 0 or less are not rewritten by a migration. They are treated
  as no cap, and a warning naming the profile id is logged.

## Consequences

- A configured limit now takes effect, including limits entered long ago.
- A limit the model does not accept makes the request fail with the provider's
  error. The connection test shows it.
- A profile with a stored value of 0 or less cannot be saved or copied until the
  field is corrected.
- Anthropic requests still carry a `max_tokens` when no cap is set, because the
  library always sends the field there: the model's registered output limit, or
  4096 when the registry has none.

## Alternatives Considered

- `with_params(max_tokens: ...)`: bypasses RubyLLM's per-provider field names.
- Putting the value into `RubyLLM::Configuration`: it has no output cap setting.
- Filling in a default when the field is blank: models that reject the field
  would stop working.
- Replacing an invalid value with nil in the connection test: the test would
  succeed with a value that cannot be saved.
