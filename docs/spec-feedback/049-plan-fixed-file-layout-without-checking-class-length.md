# SF-049: Plan put new methods in a controller that was at its RuboCop size limit

**Date**: 2026-12-08
**Feature**: specs/091-fix-sub-issue-permission
**Artifact**: plan.md
**Category**: convention-unknown
**Related**: None

## Feedback

During implementation the controller exceeded `Metrics/ClassLength` (662/650). Asked how to resolve it, the user chose to move the sub-issue private methods into a concern instead of disabling the cop or raising the limit.

## What the AI Wrote

> **Structure Decision**: keep the existing plugin layout. The only new file is the ADR. (translated from Japanese)

## Correction

> The new files are the ADR and a concern (`app/controllers/concerns/ai_helper/sub_issue_creation.rb`), split out because `AiHelperController` exceeds RuboCop's `Metrics/ClassLength` (650 lines). (translated from Japanese)

## Root Cause

The AI chose where the new methods go from the existing code layout alone. It did not compare the controller's current size with the limit in `.rubocop.yml`, although the constitution makes zero offenses a required gate.

## Prevention

Before a plan adds code to an existing class, compare its current length with `Metrics/ClassLength` / `Metrics/ModuleLength` in `.rubocop.yml`; when the addition would exceed the limit, name the new file in the plan.

**Promoted to**: Not yet
