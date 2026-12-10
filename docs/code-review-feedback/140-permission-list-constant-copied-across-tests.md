# CRF-140: The AI Helper permission list was written out in three test files

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `095-fix-anonymous-access`
**Files**: test/test_helper.rb, test/unit/anonymous_user_patch_test.rb, test/unit/util/permission_checker_test.rb, test/integration/ai_helper_anonymous_access_test.rb
**Category**: readability
**Related**: CRF-127, CRF-132, CRF-136

## Feedback

The same five permission names were declared in two constants and one inline list.

## Original Code

```ruby
AI_PERMISSIONS = %i[view_ai_helper settings_ai_helper ...].freeze
```

## Fix

`AI_HELPER_PERMISSIONS` in `test/test_helper.rb` replaces all three.

## Root Cause

Each test file was written on its own from tasks.md. The AGENTS.md rule about `test_helper.rb` names role and member setup only, so it was not applied to test data.

## Prevention

Before declaring a constant or list in a test, grep the test directory for it; when a second file needs it, define it in `test/test_helper.rb`.

**Promoted to**: AGENTS.md
