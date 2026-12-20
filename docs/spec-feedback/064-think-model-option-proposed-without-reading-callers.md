# SF-064: Proposed verifying the think model through chat without reading which features always use it

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-043, SF-059

## Feedback

The user chose option B ("enable the think model and verify it with one short chat") but pointed out: "There should be features that always use the think model, such as the project health check."

## What the AI Wrote

Clarification options for FR-015 "Think model use is limited to [how to verify the think model]":

> B: Enable the think model and run one short chat that is likely to choose the think model. ... Whether the think model is used is decided by the leader agent, so it is not guaranteed to be used every time.

The AI wrote the non-determinism caveat itself but did not look for a deterministic path.

## Correction

The spec now lists the code paths that always use the think model when it is enabled (`BaseAgent#think_chat` callers: `ProjectAgent#project_health_report`, `ProjectAgent#health_report_comparison`, `IssueReadAgent#generate_issue_reply`) and states that chat decides per step via the leader's `use_think_model`. FR-015 makes health report generation the only scenario with the think model enabled, once per provider; every other scenario runs with it disabled.

## Root Cause

The AI built the options from the request wording ("think model") and its knowledge of the leader's `use_think_model` flag, which it had grepped only far enough to see the leader. It did not grep the callers of `think_chat`, so it did not know that three features use the think model unconditionally. It noticed the option was non-deterministic but offered it anyway instead of treating that as a sign the option was incomplete.

## Prevention

Before offering options about how to exercise a code path (a model, a provider, a setting) in a test or spec, grep every caller of the method that selects that path and list which callers take it unconditionally; when an option can only reach the path non-deterministically, offer the deterministic callers as the option instead.

**Promoted to**: Not yet
