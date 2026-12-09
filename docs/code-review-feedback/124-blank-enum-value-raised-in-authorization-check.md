# CRF-124: A blank command_type or user_scope raised in the authorization check and gave a 500

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `092-fix-custom-command-permission`
**Files**: app/models/ai_helper_custom_command.rb, app/controllers/ai_helper/custom_commands_controller.rb, test/functional/ai_helper/custom_commands_controller_test.rb, test/unit/ai_helper_custom_command_test.rb
**Category**: error-handling
**Related**: CRF-123

## Feedback

Rails casts a blank enum value to nil. `permitted_for?` ran before validation and raised `ArgumentError` for nil, so a request with a blank `command_type` (or a blank `user_scope` on a user command) answered 500 where it used to show a validation error. A stored user command without a scope also made `editable_by?` raise for its creator, which broke the whole list page.

## Original Code

```ruby
return render_403 unless @command.permitted_for?(User.current)
```
`permitted_for?` ended in `else raise ArgumentError` for nil.

## Fix

Added `authorizable?`; the controller judges permission only when it is true, otherwise the save fails validation. Added `validates :user_scope, presence: true, if: :user?`. `editable_by?` lets the creator of a non-authorizable command repair or delete it. Functional and unit tests drive each branch.

## Root Cause

The AI wrote the `case`/`else raise` rule from AGENTS.md (raise on unknown union members) and the research only considered values outside the enum. It did not consider that a user-supplied blank is a value of the same union that the framework turns into nil, and no test sent one.

## Prevention

A guard that raises on an unknown union member and runs on request input is tested with the blank and nil inputs of every enum attribute it reads. User-caused input ends in a validation error, not an exception.

**Promoted to**: Not yet
