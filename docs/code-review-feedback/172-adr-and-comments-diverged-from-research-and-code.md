# CRF-172: ADR-088 and several comments did not match research, code or each other

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/104-fix-subdirectory-urls`
**Files**: docs/adr/088-browser-requests-use-server-generated-urls.md, assets/javascripts/autocompletion/ai_helper_auto_completion.js, test/javascript/sub_issues/ai_helper_sub_issues.test.js, test/test_helper.rb
**Category**: doc-comment
**Related**: CRF-157, CRF-163

## Feedback

- The ADR's rejected alternative ("no post-processing was needed") replaced the two alternatives and reasons in research R-006, and "fixed every verified feature" was wider than the three features re-checked.
- Context said two scripts guessed from `window.location.pathname` (one did not) and ignored the fourth script and the prompt cause.
- The ADR did not say that the prompt's root path depends on `config.relative_url_root`, and "Requests are correct under any prefix" covered more than the browser scripts.
- One test comment said timer errors reach `window`, another said they do not; a code comment gave an ESLint depth reason that no longer applied; a comment on the project field did not say the server ignores it.

## Fix

The ADR lists research's two alternatives with their reasons, states which scripts guessed what, names the `relative_url_root` precondition and limits the claim to the browser scripts. The comments were corrected.

## Root Cause

The ADR was written from memory of the outcome instead of from the cited research section, and comments were not re-read after the code around them changed.

## Prevention

When an ADR summarises a research decision, copy the alternatives and reasons from that section; state the scope of every general claim. After removing code, re-read the comments on the code that remains.

**Promoted to**: Not yet
