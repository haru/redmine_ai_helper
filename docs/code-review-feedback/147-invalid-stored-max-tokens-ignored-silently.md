# CRF-147: A stored max_tokens of 0 or less was ignored without a log line

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: lib/redmine_ai_helper/llm_client/base_provider.rb
**Category**: error-handling
**Related**: None

## Feedback

A database value that breaks the invariant was treated as "no cap" with nothing to show the administrator why.

## Original Code

`value if value&.positive?`

## Fix

The provider logs a warning naming the profile id.

## Root Cause

The spec asked for no cap on such values, and the visibility of ignoring them was not considered.

## Prevention

When stored data is deliberately ignored, log a warning that names the record id.

**Promoted to**: Not yet
