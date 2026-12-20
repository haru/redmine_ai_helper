# CRF-170: Wiki completion posted to `undefined` when `config.endpoint` was missing

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/104-fix-subdirectory-urls`
**Files**: assets/javascripts/autocompletion/ai_helper_wiki_autocompletion.js, test/javascript/autocompletion/ai_helper_wiki_autocompletion.test.js
**Category**: error-handling
**Related**: CRF-154

## Feedback

After the URL was taken only from `config.endpoint`, a missing or empty value reached `fetch(undefined)`, which posted to a page-relative URL; the 404 was swallowed by `callCompletionAPI`'s `.catch` and nothing was shown. The other two scripts throw an Error naming the missing attribute (spec R-003).

## Fix

`initializeWikiCompletion` throws `#ai-helper-wiki-textarea-overlay data-config is missing endpoint` when the overlay and textarea exist but the endpoint is missing or empty. A Vitest case covers both inputs and checks that `AiHelperAutoCompletion` is not created. See SF-072.

## Root Cause

The fix removed the old URL-building code and passed the config value through, without asking what happens when the value is absent; the throw rule was applied to the two scripts that use data attributes.

## Prevention

When a change replaces a computed value with one read from the server, add the guard for a missing value in the same change, for every script that reads such a value, with a test for missing and empty.

**Promoted to**: Not yet
