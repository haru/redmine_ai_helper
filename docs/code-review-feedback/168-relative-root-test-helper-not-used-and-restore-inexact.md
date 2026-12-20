# CRF-168: The shared relative-root test helper was bypassed by three functional tests and restored state inexactly

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/104-fix-subdirectory-urls`
**Files**: test/test_helper.rb, test/unit/relative_url_root_test_helper_test.rb, test/functional/ai_helper_controller_test.rb, test/functional/ai_helper_dashboard_controller_test.rb, test/functional/ai_helper_wiki_typo_overlay_test.rb
**Category**: test-gap
**Related**: CRF-164, CRF-127, CRF-132

## Feedback

- Three functional test files saved, set and restored `Redmine::Utils.relative_url_root` and `default_url_options[:script_name]` by hand (one with its own `use_prefix`), although `with_relative_url_root` existed.
- The helper's `ensure` guarded both restores with `if original_root`, which only exists to skip the case where validation raised; a nil root came back as `""`, an absent `:script_name` key came back as a key holding nil, and a failing first restore skipped the second.
- Its tests checked only `relative_url_root` after an exception, not `script_name`.

## Fix

The three files call `with_relative_url_root("/redmine") { ... }`. The helper reads the raw `ActionController::Base.relative_url_root`, remembers whether the key existed, and restores both values in nested `ensure` blocks. New tests cover a nil root, an absent key, the exception path for both values, a failing root restore, and unchanged state after an invalid argument.

## Root Cause

The helper was written after the functional tests had their own setup, and the tasks note still pointed to the older pattern, so the callers were not moved. The restore code was written for the normal path and tested through values that compare equal after `to_s`.

## Prevention

When a shared test helper is added for a setup that tests already do by hand, move every existing hand-written copy to it in the same change (grep the setup lines). A helper that restores global state restores the exact original (nil, absent key), runs every restore even if one raises, and has a test for each of these.

**Promoted to**: Not yet
