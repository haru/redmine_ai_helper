# CRF-125: Tests for the new authorize_ai_helper guard were masked by other guards

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `092-fix-custom-command-permission`
**Files**: test/functional/ai_helper/custom_commands_controller_test.rb
**Category**: test-gap
**Related**: CRF-120

## Feedback

The 403 tests for `create`, `edit`, `update` and `destroy` used project commands, so `permitted_for?` or `editable_by?` produced the same 403 with the new `authorize_ai_helper` guard removed. The non-admin success paths for project and project-limited commands were also missing.

## Original Code

Tests posted a project command in a project where the user lacked `view_ai_helper`.

## Fix

Added tests with common user commands (not project-bound, creator is the user), including closed, archived and module-disabled projects for an administrator, and the non-admin success paths. Removing the guard from the four actions now fails five tests.

## Root Cause

The AI chose the nearest fixture, a project command, without asking which other check could give the same 403. CRF-051 was not applied to the new before_action.

## Prevention

For a new before_action guard, choose the input so that no other layer can produce the outcome, and run the test once with the guard removed.

**Promoted to**: Not yet
