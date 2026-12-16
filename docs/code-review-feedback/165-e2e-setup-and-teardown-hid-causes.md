# CRF-165: E2E setup was not repeatable and its teardown and reporters hid or replaced the real error

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run: code, errors)
**Feature**: branch `feature/105-playwright-e2e-tests`
**Files**: e2e/support/provider_suite.js, e2e/support/admin.js, e2e/support/fixtures.js, e2e/support/scenarios/health_report.js, e2e/lib/secret_scan_reporter.js, e2e/server/seed.rb, e2e/server/llm_call_recorder.rb
**Category**: error-handling
**Related**: CRF-164 (teardown rule, CRF-110 in AGENTS.md)

## Feedback

- `beforeAll` created the model profiles with fixed names; Playwright reruns it in a new worker after any failed test, so the uniqueness validation rejected the form, the cause ("Name has already been taken") was hidden behind a `#flash_notice` timeout, and every later scenario of the provider failed.
- `health_report.js` switched the Think model off in `finally`; a failing cleanup replaced the scenario's error.
- Fixture teardown skipped `context.close()` when the screenshot threw; a failed login leaked the context.
- The secret-scan reporter threw ENOENT when the server failed to start (no teardown had created the roots), burying the real message.
- `seed.rb` used `project.wiki || Wiki.create!`; the recorder's `ensure` also wrapped `options.fetch(:model)`, so a call without model wrote a bad record.

## Original Code

```js
test.beforeAll(async ({ browser }) => { ... name: `E2E ${label} Base` ... });
...
} finally { await setThinkModel(adminPage, false); }
```

## Fix

Per-worker profile names and `#errorExplanation` reported by `createModelProfile`; error collection (`AggregateError`) in the health report and `releasePage`; context closed on login failure; `scanRunArtifacts` creates missing roots; seed raises instead of falling back; the model is read before the recorder's `begin`/`ensure`.

## Root Cause

The setup was written for the first run only, without asking what a Playwright worker restart re-executes. The teardown rule (CRF-110) and the no-fallback rule were in AGENTS.md but were applied to library code, not to test support code, and the reporter's precondition (roots exist) was assumed from a hook that does not always run.

## Prevention

For every `beforeAll`/seed step, list what a second execution in the same database does (name uniqueness, existing rows) and make it repeatable or unique; a helper that submits a form asserts the validation-error element and puts its text in the failure. In test support code, apply CRF-110 to every `finally` that can throw, and have a hook that scans or reads run output create its inputs instead of relying on another hook.

**Promoted to**: Not yet
