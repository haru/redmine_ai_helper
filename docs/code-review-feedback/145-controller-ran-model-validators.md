# CRF-145: The controller ran the model validators by hand

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: app/controllers/ai_helper_model_profiles_controller.rb, app/models/ai_helper_model_profile.rb
**Category**: readability
**Related**: None

## Feedback

A private controller method iterated `validators_on(:max_tokens)`, which ignores `if:`/`unless:`/`on:` and was not pinned by a test.

## Original Code

`AiHelperModelProfile.validators_on(:max_tokens).each { |validator| validator.validate(profile) }` in the controller.

## Fix

Moved to `AiHelperModelProfile#max_tokens_errors`, with a test that the validators have no conditions.

## Root Cause

The check was written where it was needed (the connection test) instead of next to the rule it depends on.

## Prevention

Code that relies on how a model declares its validations belongs in that model, with a test for the assumption.

**Promoted to**: Not yet
