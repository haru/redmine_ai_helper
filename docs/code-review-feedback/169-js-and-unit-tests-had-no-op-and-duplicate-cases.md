# CRF-169: Some new tests checked nothing, repeated each other or leaked page state

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/104-fix-subdirectory-urls`
**Files**: test/javascript/project_health/ai_helper_master_detail.test.js, test/javascript/sub_issues/ai_helper_sub_issues.test.js, test/javascript/autocompletion/*.test.js, test/unit/prompt_template_callers_test.rb, test/unit/base_agent_test.rb, test/unit/util/system_prompt_test.rb, test/functional/ai_helper_wiki_typo_overlay_test.rb
**Category**: test-gap
**Related**: CRF-006, CRF-024, CRF-042, CRF-077

## Feedback

- A network-level failure test called `xhr.onerror?.()`, but the code sets no `onerror`, so it could not fail.
- The "template declares root_path" test existed in three files and one was named "variables declared equal variables given" while checking only `includes`.
- Page-URL resets (`history.replaceState({}, "", "/")`) ran at the end of a test body, so a failed assertion left the URL for the next test.
- The history container was built seven times, outside the master pane where the ERB renders it; missing/empty cases were copied tests; a leftover `projectId` argument only built a URL string; the negative assertion for the removed key checked one spelling.

## Fix

The no-op test and two duplicate declaration tests were deleted and the remaining one renamed; the URL reset moved to `afterEach`; a `mountHistory` helper places the container in the master pane; missing/empty cases use `it.each`; the `projectId` argument was removed; the negative assertion checks four spellings and that the config was found.

## Root Cause

Tests were added next to the nearest existing one and copied. The no-op test was written for a code path (`onerror`) that was assumed, not read.

## Prevention

Before keeping a test of a failure path, confirm the code under test has that path (read the handler); a test that cannot fail without the guard is removed or rewritten. Page state a test changes is restored in `afterEach`, not at the end of the body.

**Promoted to**: Not yet
