# SF-057: Added numeric validation without considering surrounding whitespace in the input

**Date**: 2026-12-11
**Feature**: specs/099-send-configured-max-tokens (branch `bugfix/099-send-configured-max-tokens`)
**Artifact**: spec.md
**Category**: scope-gap
**Related**: SF-051

## Feedback

During `/speckit-plan`, measurement showed that the new save-time validation rejects `" 1024 "` (a positive integer with surrounding spaces). Asked whether to keep rejecting it, the user answered: "Trim the input value in the UI."

## What the AI Wrote

FR-008 listed only `0`, negatives, decimals and non-numeric text as rejected and blank / positive integers as accepted, with no word on whitespace. An edge case said:

> モデルプロファイルの画面の入力欄と表示は変えない。変わるのは保存時の検証(FR-008)だけである。

(The model profile form and display do not change; only the save-time validation changes.)

## Correction

- Added FR-011: the model profile form trims surrounding whitespace from the max_tokens value before saving and before the connection test; other fields are unchanged.
- Added User Story 3, scenario 6 (`" 1024 "` is sent as `1024` and saved).
- The edge case now lists the trimming as a form change, and states that the server still rejects untrimmed input that bypasses the form.
- SC-005 refers to the value after trimming.

## Root Cause

The AI enumerated invalid inputs by thinking about how ActiveModel casts values (`"abc"` → 0, `"12abc"` → 12, `"1.9"` → 1) and tested only those inputs. It did not consider inputs that a user would regard as valid but the strict rule rejects, such as a pasted value with spaces, so the user-facing consequence (a correct number refused) never reached a question. Writing "the form does not change" closed off the UI-side handling without asking.

## Prevention

When a spec adds validation to a free-text input, list in the spec how values a user would consider valid but malformed are handled (surrounding whitespace, full-width digits, thousands separators), measure each against the planned rule, and ask the user when any of them is rejected.

**Promoted to**: Not yet
