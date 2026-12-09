# CRF-127: Custom command rule and test member setup were duplicated

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `092-fix-custom-command-permission`
**Files**: app/models/ai_helper_custom_command.rb, app/controllers/ai_helper/custom_commands_controller.rb, test/test_helper.rb, test/functional/ai_helper/custom_commands_controller_test.rb, test/unit/ai_helper_custom_command_test.rb
**Category**: readability
**Related**: CRF-122

## Feedback

`project_bound?` lived in the controller although the model's `permitted_for?` uses the same grouping, `permitted_in_project?` repeated `PermissionChecker.module_enabled?`, the exact-permission member setup existed twice plus inline copies, and `grant_global_permission(_user)` ignored its argument.

## Original Code

A private `project_bound?(command)` in the controller and two copies of the role/user/member setup in tests.

## Fix

`project_bound?` is a model method, `permitted_in_project?` calls `PermissionChecker.module_enabled?`, `create_member_with_exact_permissions` is in `ProjectMemberTestHelper`, and the unused argument is gone.

## Root Cause

The AI wrote each file in turn and did not look for the existing helper (`PermissionChecker`) or for the same setup in the neighbouring test file.

## Prevention

Before adding a permission check or a test setup, grep `PermissionChecker` and `test/test_helper.rb` for an existing one; put a rule about a model's state on the model.

**Promoted to**: Not yet
