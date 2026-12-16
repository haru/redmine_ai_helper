# SF-066: Contract asserted a Base-model call for a feature that only calls the Think model

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: contracts/e2e-runner.md, tasks.md (T020)
**Category**: unconfirmed-assumption
**Related**: SF-064

## Feedback

After `/speckit-analyze` reported the problem, the user asked for it to be fixed ("修正して"): the contract's per-scenario assertions require at least one Base-model call in every feature scenario, but health report generation never makes one.

## What the AI Wrote

> | ≥ 1 call to the provider's Base model during the test | every feature scenario |
> | exactly 1 call to the Think model during the test | #12 |

and T020: "`expectCalls(llmCalls, {think: 0|1})` (≥ 1 Base call; Think 0, or exactly 1 for #12)".

## Correction

The Base-call row now applies to "every feature scenario except #12 (health report generation calls only `think_chat`, so with Think enabled it makes no Base call)". T020 asserts only "exactly 1 Think call" for #12 and does not assert Base calls there.

## Root Cause

The AI wrote one uniform assertion table and applied "Base ≥ 1" to all features. It had already read `ProjectAgent#project_health_report` for the Think-model section of the spec (SF-064), but did not carry the fact that it calls only `think_chat` into the per-scenario assertions. The check that would have caught it: read the method that each assertion row's feature runs.

## Prevention

When a contract states a per-feature assertion about which model or tool is called, read the agent method behind every feature that the row covers and list each exception in the row; do not write "every feature" for a call count without that check.

**Promoted to**: Not yet
