# SF-069: E2E spec assumed plugin and Playwright behaviour that implementation showed to be different

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: data-model.md, contracts/e2e-runner.md, research.md, plan.md, tasks.md
**Category**: unconfirmed-assumption
**Related**: SF-066, SF-067

## Feedback

After `/speckit-implement`, the AI reported five places where the implementation had to leave the spec, and the user asked for the spec to be corrected to match.

## What the AI Wrote

- LLM call record "`provider`, `model`" and "at least one call to the Base model" proves an answer.
- Result check "visible and non-empty" is enough to read the call counts afterwards.
- `globalTeardown` scans `e2e/playwright-report/` for keys; harness tests are in the same `testMatch` as the scenarios; Playwright's `webServer` refuses a busy port 4000; skipped tests carry their reason in the report.

## Correction

Record gains `status` (`ok`/`error`) and the contract asserts zero failed calls; a completion marker is awaited before counts are read (#13 export links, #12 saved report in the history); the scan excludes `e2e/.run/db/` (keys are stored there by design) and a JSON reporter plus a last scan reporter cover the reports written after `globalTeardown`; harness tests use `harness.config.js`; `start.sh` checks port 4000 itself; the skip reason is part of the test title.

## Root Cause

The spec was written from reading code and docs, but never from observing a run. The plugin shows a provider error as an ordinary assistant message, a streamed result is non-empty before it ends, the model profile keys are stored in the database, the HTML report is zipped, `globalTeardown` runs before the reports are written, `webServer` only detects a server that answers the URL with a success status, and the `list` reporter does not print skip reasons. None of this is visible in the files the AI read.

## Prevention

When an E2E spec states what an assertion, a scan or a harness hook proves, run the mechanism once against a failing case first (an invalid key, a planted key, a busy port, a skipped test) and write the observed result into research.md; mark every such claim "not yet observed" until then.

**Promoted to**: Not yet
