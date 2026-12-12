# SF-058: Required "same as before" while the new rule changed the endpoint for some model names

**Date**: 2026-12-12
**Feature**: specs/101-openai-compatible-api-protocol (branch `bugfix/101-openai-compatible-api-protocol`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-001, SF-016

## Feedback

During `/speckit-plan`, the AI found that FR-002 and SC-002 contradict each other for some model names and asked the user which to keep. The user answered: always send to `/responses` when "Responses API (/responses)" is chosen, and accept that those model names change endpoint compared with 3.14.0.

## What the AI Wrote

> **FR-002**: … (Chat Completions なら `chat/completions`、Responses なら `responses`)。

> **SC-002**: API の種類に Responses を選んだ OpenAI 互換のプロファイルが送るリクエスト(送信先、出力上限のフィールド、ユーザー識別子)は、修正前の 3.14.0 と同じである。

> (Assumptions) OpenAI 互換では、自動選択は常に Responses になるため(audio/realtime/検索系のモデル名を除く)。

(FR-002: Responses means `/responses`. SC-002: Responses requests are identical to 3.14.0. The assumption itself notes that 3.14.0 sent audio/realtime/search model names to Chat Completions.)

## Correction

- Clarifications: new entry recording the user's choice.
- FR-002: "モデル名にかかわらず、選んだ API に送る" (regardless of the model name).
- SC-002: added an exception — model names containing audio/realtime and RubyLLM's OpenAI search model names went to `/chat/completions` in 3.14.0 and go to `/responses` after the fix.
- Assumptions: noted that these names also go to `/responses` when Responses is chosen.

## Root Cause

The AI wrote the new rule (FR-002) from the option label and the "unchanged" criterion (SC-002) from the goal of not breaking existing users, and it read `OpenAI#protocol_for` well enough to write the audio/realtime/search exception into the Assumptions. It did not compare that exception against FR-002 and SC-002, so the spec required two outcomes that differ for exactly the inputs it had named. The exception was treated as background for why there is no third option rather than as a case each requirement had to decide.

## Prevention

When a spec both prescribes a new behaviour and requires the result to be "the same as before" (an "unchanged" / "same as version X" criterion), list the inputs for which the old behaviour differs from the new rule — including every exception the spec itself mentions — and for each one either write it as an explicit exception to the criterion or ask the user which requirement wins.

**Promoted to**: Not yet
