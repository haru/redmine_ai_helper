# CRF-123: The sub-issue generator inserted a 403 page into the issue screen as if it were a draft

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `091-fix-sub-issue-permission`
**Files**: assets/javascripts/sub_issues/ai_helper_sub_issues.js, test/javascript/sub_issues/ai_helper_sub_issues.test.js
**Category**: error-handling
**Related**: CRF-054

## Feedback

A user who holds `add_issues` and `manage_subtasks` but may add no tracker sees the generator button. Generating answers 403 with a whole Redmine page, because `fetch` sends no `X-Requested-With`. The script did not check `response.ok` and inserted that page into the screen with `innerHTML`.

## Original Code

```js
.then(function(response) { return response.text(); })
.then(function(html) { container.innerHTML = html; })
```

## Fix

A non-ok response now throws, which reaches the existing catch and shows the existing error message. A Vitest test covers the 403 answer.

## Root Cause

The AI treated the new 403 as a server-side outcome only. It did not follow the response from the controller's `deny_access` to the script that consumes it, and the existing script had no failing-status path, so the new status was never exercised.

## Prevention

When a change adds a status that a screen can now receive (403, 404, 422), follow the response to the script that consumes it and test that script with that status. A `fetch` consumer checks `response.ok` before using the body.

**Promoted to**: Not yet
