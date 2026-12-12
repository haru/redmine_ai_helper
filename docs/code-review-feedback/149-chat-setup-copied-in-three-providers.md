# CRF-149: Chat setup steps were copied in three providers

**Date**: 2026-12-11
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/099-send-configured-max-tokens`
**Files**: lib/redmine_ai_helper/llm_client/{base,azure_open_ai,open_ai_compatible}_provider.rb
**Category**: readability
**Related**: CRF-115, CRF-122

## Feedback

Adding the output cap required the same line in three `create_chat` methods.

## Original Code

Instructions, tools, temperature and user id were applied separately in each provider.

## Fix

Added `BaseProvider#configure_chat`.

## Root Cause

The new step was appended to each existing copy without extracting the shared sequence.

## Prevention

When the same new line must go into several methods, extract the shared sequence in that change.

**Promoted to**: Not yet
