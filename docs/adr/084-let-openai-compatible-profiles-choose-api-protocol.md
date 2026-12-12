# ADR-084: Let OpenAI-compatible profiles choose the API protocol

**Date**: 2026-12-12
**Status**: Accepted

## Context

Since the RubyLLM 2.1 migration (ADR-049), every OpenAI-compatible profile talks to the Responses API (`/responses`), because RubyLLM 2.2.3 selects the protocol automatically and `Providers::OpenAI#protocol_for` only returns `:chat_completions` for the search-mode models in `Capabilities::SEARCH_MODELS` and models whose name matches `/audio|realtime/`. Servers that do not implement the Responses API (many Ollama, vLLM and LM Studio setups) therefore cannot be used at all (issue #596). ADR-049 recorded this as a negative consequence but deliberately left the decision to RubyLLM; this ADR supersedes that part for OpenAI-compatible profiles. ADR-049 itself is unchanged.

A per-profile switch also has to state where the choice lives and how the stored value reaches the request, because `config.openai_protocol` and `Chat.new(protocol:)` differ in scope: the config setting also changes embeddings (`Provider#embed` resolves `configured_protocol` for `operation: :embed`), tokenization and `default_protocol`, while a per-chat protocol override lives in `Chat`'s `@protocol` and reaches only chat-scoped provider calls (`complete`, `render`, `count_tokens`, message preprocessing, ...) and never `embed`/`tokenize` (measured on RubyLLM 2.2.3). `Chat#switch_to_fallback_model` resets `@protocol` when the fallback is on another provider; the plugin never calls `with_fallbacks`.

## Decision

- Add `ai_helper_model_profiles.api_protocol` (`string`, `default: "responses"`, `null: false`). Existing rows become `"responses"`, which is what RubyLLM picked before the column existed, so their endpoint does not change except for the audio/realtime-named and search-mode models listed in Consequences. The values are the RubyLLM protocol names `"chat_completions"` and `"responses"`, so no mapping table beyond one `case` is needed. No `enum`, no data migration: `add_column`'s default fills the existing rows.
- Validate `api_protocol` with an unconditional `validates :api_protocol, inclusion: { in: API_PROTOCOLS }`. Unconditional because the connection test runs the validators directly (`#connection_test_errors` runs the `max_tokens` and `api_protocol` validators, which ignore `if:`/`unless:`/`on:` options), and a conditional validation would make saving and the connection test disagree. A non-OpenAI-compatible profile keeps the stored value; it is simply unused there.
- Convert the stored value in `OpenAiCompatibleProvider#create_chat` only: `context.chat(model:, provider: :openai, protocol: ruby_llm_protocol, assume_model_exists: true)`, where `ruby_llm_protocol` is a private `case` over the two constants that raises `ArgumentError` (naming the profile id and value) on anything else. `build_context` and `embed` are unchanged and `config.openai_protocol` is not set, so embeddings keep going to `{base}/embeddings` with `{model, input}` regardless of the choice. `OpenAI`, `Azure OpenAI`, `Anthropic` and `Gemini` providers keep calling `context.chat` without `protocol:`.
- Pass `:responses` explicitly when Responses is chosen, instead of leaving the choice to RubyLLM. Per the clarification answer (2026-12-12), the option is labelled "Responses API (/responses)", so the request must go there whatever the model is named. Only models whose name matches `/audio|realtime/` (plus the search-mode models) change endpoint compared to RubyLLM's automatic selection, because `protocol_for` used to route them to `/chat/completions`.
- Render the choice as radio buttons in the profile form (`p#ai-helper-model-api-protocol` between Base URI and HTTP proxy, `label.block` per option, like Redmine's `SettingsHelper#setting_multiselect`), show it on the detail view of OpenAI-compatible profiles only, and let the existing `handleLlmTypeChange` toggle visibility. No new CSS, no HTML from JavaScript.
- Replace `#max_tokens_errors` with `#connection_test_errors`, which returns `errors.full_messages_for` for `max_tokens` and then `api_protocol`; the controller keeps its single check and returns `422 { success: false, error: }` without calling the LLM when either value is invalid.

## Consequences

- Positive: OpenAI-compatible servers without a Responses API work again by choosing Chat Completions; the request then goes to `{base}/chat/completions` with the output cap in `max_completion_tokens` and the user ID in `safety_identifier` (measured with `RubyLLM::Chat#render` and a stubbed `Faraday::Connection#run_request`).
- Positive: Profiles choosing Responses keep sending to `{base}/responses` with `max_output_tokens`, including for audio- or realtime-named models, matching the option label.
- Positive: The choice is per profile, so the main model and the Think model can use different APIs.
- Negative: Audio- and realtime-named models on a Responses profile now go to `/responses` although RubyLLM would have picked `/chat/completions`; a server that only implements Chat Completions for those models needs the Chat Completions choice instead.
- Negative: An invalid stored value (only possible through a path that skips validation) fails conversation creation with an `ArgumentError` instead of falling back to a default protocol.
- Negative: Non-OpenAI-compatible profiles carry the column unused; the form hides it for them and the value has no effect there.

## Alternatives Considered

- Set `config.openai_protocol` in `build_context`: one line instead of a `case`, but the setting also reaches embeddings, tokenization and `default_protocol`, so the embedding endpoint would depend on a chat-only choice. Rejected; per-chat `protocol:` affects conversations only.
- A boolean column `use_chat_completions`: cannot grow a third value, and the value would not correspond to RubyLLM's protocol names, adding a mapping branch on top of the `case`. Rejected in favour of a string holding the protocol name itself.
- Column name `openai_compatible_protocol`: states where the value applies, but that is better expressed by a predicate such as `#api_protocol_applicable?` than by the name. Review of feature 101 added that predicate for the detail view; the column keeps `api_protocol` to match the form label "API type". Rejected.
- An `#api_protocol_errors` method next to `#max_tokens_errors`: two same-shaped methods and two controller branches. Rejected in favour of one `#connection_test_errors`.
- Drive `#connection_test_errors` from `valid?`: `valid?` also rewrites temperature (GPT-5 handling) and validates every attribute, so the connection test would reject values saving accepts. Rejected, as for the earlier `#max_tokens_errors`.
- `to_sym` the stored value into the protocol: RubyLLM's `fetch_protocol` would then raise its generic "is not a protocol of OpenAI" error, which never names the profile. Rejected in favour of a `case` whose `else` names the profile id and value.
- Pass `nil` for Responses and keep RubyLLM's automatic selection: identical requests to 3.14.0 for every model, but contradicts the option label for audio/realtime/search-named models. Rejected by the clarification answer.
