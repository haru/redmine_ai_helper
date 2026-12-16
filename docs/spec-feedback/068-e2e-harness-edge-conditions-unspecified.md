# SF-068: E2E harness left timeout, equal model names and support tests unspecified

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: tasks.md, contracts/e2e-runner.md, data-model.md, research.md
**Category**: scope-gap
**Related**: SF-051, SF-057

## Feedback

After `/speckit-analyze`, the user asked for the findings to be fixed: (1) the per-test timeout (5 min) equalled the #12 LLM wait (5 min); (2) nothing stopped Base and Think model names from being equal although calls are classified by model name; (3) `00-smoke` and `05-no-llm` matched `testMatch` but belonged to no provider, so when they run and whether they count as scenarios was undefined.

## What the AI Wrote

"test timeout 5 min" next to "LLM-wait timeout 3 min (#12 5 min)"; provider config rule "`thinkModel` non-blank"; support specs listed in tasks with no selection rule, and T040 "run it with dummy keys".

## Correction

Test timeout 7 min; equal Base/Think names rejected before start (contract error row, data-model rule, T015 test); support tests defined as once-per-run, LLM-free, not counted in SC-005 and skipped when `E2E_FEATURE` is set.

## Root Cause

Each value or rule was written correctly in isolation. The AI did not check them against each other (timeout versus wait), against the mechanism that depends on them (name-based call counting), or against the selection rules for tests added later in tasks.

## Prevention

For every limit, classifier or added test in a harness spec, list what else depends on it and check the combination: a timeout must exceed the longest wait inside it, a value used as a key must be validated unique, and every test file under `testMatch` must have a stated selection rule.

**Promoted to**: Not yet
