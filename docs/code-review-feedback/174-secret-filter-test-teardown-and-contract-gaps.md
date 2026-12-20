# CRF-174: Secret filter tests had a nil-absorbing `&.`, a single-failure teardown and a half-tested contract

**Date**: 2026-12-20
**Source**: Local AI review (speckit-review-run: tests, errors, types, simplify)
**Feature**: branch `107-filter-secret-params-log`
**Files**: test/unit/lib/secret_parameter_filter_test.rb, test/integration/ai_helper_secret_parameter_log_test.rb
**Category**: test-gap
**Related**: CRF-003, CRF-009, CRF-164

## Feedback

- `ActiveRecord::Base.filter_attributes&.dup` let a nil absorb silently (`filter_attributes` is always an Array).
- The unit teardown and `capture_logs` restored two independent globals one after the other, so a raise in the first skipped the second (CRF-110).
- Contract C-4 names `AiHelperSetting#inspect`, but only `AiHelperModelProfile#inspect` was tested.
- Count assertions used `count { |e| e == :x }` and the second-install setup saved variables that proved nothing extra.

## Original Code

```ruby
@saved_filter_attributes = ActiveRecord::Base.filter_attributes&.dup
Rails.application.config.filter_parameters.replace(@saved_filter_parameters)
ActiveRecord::Base.filter_attributes = @saved_filter_attributes
```

## Fix

Plain `.dup`; teardown and `capture_logs` use nested `ensure` so every restore runs; a test for `AiHelperSetting#inspect`; `count(:x)` and fewer saved variables.

## Root Cause

The setup was copied from the "save, change, restore" idiom without applying the AGENTS.md rules on `&.` (CRF-003/009) and multi-resource teardown (CRF-110), and the contract table was not walked row by row against the tests.

## Prevention

When a test helper restores several independent globals, nest the restores in `ensure` so each runs. Do not use `&.` on a value that Rails always sets. After writing tests for a contract table, check each model or case the row names has its own test.

**Promoted to**: Not yet
