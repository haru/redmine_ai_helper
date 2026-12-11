# SF-055: Left the connection test unvalidated after adding save-time validation, without asking

**Date**: 2026-12-11
**Feature**: specs/099-send-configured-max-tokens (branch `bugfix/099-send-configured-max-tokens`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-019, SF-020

## Feedback

During `/speckit-clarify`, the AI asked what the model profile connection test should do when the max_tokens field holds a value that saving would reject (`0`, `-5`, `1.9`, `abc`, `12abc`). The user chose option A: "check max_tokens in the connection test with the same rule as saving; for an invalid value, do not send the request to the LLM and show the same error as on save." This replaced the behaviour the AI had already written into the spec.

## What the AI Wrote

Earlier in the same spec session the user had chosen to reject invalid max_tokens values on save (FR-008). The AI then wrote this edge case without asking:

> 接続テスト(`AiHelperModelProfilesController#test_connection`)は、入力欄の値から保存しないプロファイルを組み立てて実行し、モデルの検証は行わない(必須項目だけを個別に確認する)。この動作は変えない。そのため入力欄に不正な値があっても接続テストは実行され、整数に変換した値が使われる。`abc` や `0` は上限なし(FR-003)、`12abc` は 12、`1.9` は 1 として送られる。こうした値は保存時に FR-008 の検証で拒否される。

(The connection test builds an unsaved profile from the form and does not run model validation; this stays unchanged. So it runs with invalid input, using the integer-cast value: `abc`/`0` mean no limit, `12abc` is sent as 12, `1.9` as 1. Such values are rejected on save by FR-008.)

## Correction

- The edge case now says the connection test checks max_tokens before calling the LLM, like it already checks required fields, and returns an error for a value FR-008 rejects.
- Added FR-010: the connection test validates max_tokens with the FR-008 rule, sends no LLM request for an invalid value, and returns the same message as the save-time validation error; a blank value runs the test with no limit.
- Added User Story 3 acceptance scenario 5 and extended SC-005 to cover the connection test.
- Recorded the answer in the Clarifications section.

## Root Cause

The AI based the edge case on the current controller code: `test_connection` builds a profile with `safe_attributes` and checks only required fields by hand, so "no validation" is today's behaviour. When the user's answer added validation on save, the AI listed the other path that takes the same input (the connection test) but treated keeping it as-is as the default, and wrote "この動作は変えない" as settled. It should have noticed that the new rule created a visible inconsistency (the test passes, or runs with an unexpected limit such as 12, for a value that saving rejects) and asked whether the connection test should follow the same rule. It did not ask because it judged keeping existing behaviour to be the safe, no-change choice, although the inconsistency itself was introduced by this spec.

## Prevention

When a spec adds a validation or normalisation rule to one path that accepts an input, list every other path that accepts the same input (connection tests, previews, copy, API, imports) and, for each, ask the user whether it applies the same rule. Do not write "unchanged" for a path whose behaviour becomes inconsistent with the new rule.

**Promoted to**: Not yet
