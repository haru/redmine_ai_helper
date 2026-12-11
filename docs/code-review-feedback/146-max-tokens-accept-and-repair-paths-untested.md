# CRF-146: Tests of the max_tokens validation missed the accept and repair paths

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: test/functional/ai_helper_model_profiles_controller_test.rb
**Category**: test-gap
**Related**: None

## Feedback

No connection test sent a valid positive value, and no test repaired a profile holding a stored 0.

## Original Code

Only rejected values and a blank value (skipped by `allow_nil`) were posted.

## Fix

Added both tests, plus schema with cap, whitespace-only input, a negative value in Langfuse and a form without a surrounding element.

## Root Cause

Tests followed the requirement to reject invalid values; the success paths of the new validation were assumed to work.

## Prevention

A new validation gets a test that a valid non-blank value passes through each entry point, and one that an invalid stored record can be corrected.

**Promoted to**: Not yet
