# CRF-126: Custom command docs overstated admin access, the lists and the 404

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `092-fix-custom-command-permission`
**Files**: README.md, wiki/pages/custom-commands.md, docs/adr/078-custom-command-authorization.md, app/models/ai_helper_custom_command.rb, app/controllers/ai_helper/custom_commands_controller.rb
**Category**: doc-comment
**Related**: CRF-121

## Feedback

The README and wiki said administrators can edit and delete any command, that the lists show only permitted items, and that another project's URL gives 404. In fact administrators are refused when the module is disabled or the project is closed or archived, the lists are unchanged (only the links are gated), and a user without `view_ai_helper` there gets 403 before the 404.

## Original Code

"Administrators can edit and delete any command." "The form and the lists show only what is permitted."

## Fix

The statements were narrowed to what the code does; the Non member role and the controller guard comments were added; the ADR gained the 403 precedence and two alternatives from research.

## Root Cause

The AI summarised the rule in one sentence per page and did not re-check each sentence against `authorize_ai_helper`, `available_for` and `User#allowed_to?` ordering.

## Prevention

Before a doc says "any", "only" or "always" about access, trace the request through every before_action and `allowed_to?` and word the exceptions.

**Promoted to**: Not yet
