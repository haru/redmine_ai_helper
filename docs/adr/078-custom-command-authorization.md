# ADR-078: Authorize custom command creation, editing and deletion

**Date**: 2026-12-09
**Status**: Accepted

## Context

`AiHelper::CustomCommandsController` required only a login for `new`, `create`, `edit`, `update` and `destroy`. A user could create a command in a project where they lacked `view_ai_helper`, move their own command into another project through the URL, and create global commands that every user can invoke. Part of GHSA-qfgh-r97h-hmvj (finding 3).

## Decision

- **New permission** `manage_ai_helper_global_custom_commands` in the `ai_helper` module, `require: :loggedin`, bound to no action. It is checked with `user.allowed_to?(:manage_ai_helper_global_custom_commands, nil, global: true)`, the same check Redmine uses for creating projects, so a role in any project grants it. It is not given to any role by a migration.
- **One rule** in `AiHelperCustomCommand#permitted_for?(user)`: global needs the new permission; project and project-limited user commands need a project and `view_ai_helper` in it; common user commands need a login; any other type or scope raises `ArgumentError`.
- `authorize_ai_helper` now also guards `new`, `create`, `edit`, `update` and `destroy`: `view_ai_helper` on a project URL, a login otherwise.
- `find_command` (after `authorize_ai_helper`) answers 404 for a project-bound command (project, or user with the project-limited scope) requested from another project's URL or from a URL without a project; a user without `view_ai_helper` in that other project gets 403 first. Global and common user commands load from any URL.
- `create` and `update` call `permitted_for?` on the state the command would have after the save, before saving and before validation, and answer 403 when it is false. `update` is thus checked before and after the change. A command that is not `authorizable?` (blank type, or a user command without a scope) is not judged and fails validation, which requires a user scope for user commands; its creator can still edit or delete a stored one.
- `editable_by?` keeps administrators and the creator, and asks the creator to still satisfy `permitted_for?`, so a creator who lost the permission cannot edit or delete the command.
- The form offers only the types and scopes `permitted_for?` accepts (`selectable_command_types`, `selectable_user_scopes`).
- The unused `visible_to?` is removed.

## Consequences

- Positive: one rule decides creation, update, edit, delete and the form choices.
- Negative: after the upgrade, only administrators can create, edit or delete global commands until an administrator grants the new permission to a role. Existing global commands keep working for everyone who invokes them.
- Negative: a Non member role holding the permission lets every logged-in user create global commands. This is Redmine's behaviour for `require: :loggedin` permissions.
- The permission is not tied to the module being enabled in a project, as with Redmine's project creation.

## Alternatives Considered

- **`require: :member`**: the permission could not be given to the Non member role.
- **A migration granting the permission to existing roles**: the specification keeps global commands administrator-only until an administrator decides.
- **Checking the permission only in projects with the module enabled**: a rule of its own, unlike Redmine's `global: true` check.
- **Map the actions to `view_ai_helper` in `init.rb` and use `authorize`**: it cannot be used on URLs without a project, so two checks would remain.
- **Check in the model validation**: it would read `User.current` from the model and affect saves from the console and tests.
- **Fix `project` on update instead of answering 404**: it does not express "only from the owning project's URL", and edits from a URL without a project and type changes would need separate rules.
- **A controller private method for the rule, or conditions written in the view**: the form, the links and the actions would each hold a copy and could disagree.
- **A new method next to `editable_by?`**: every caller would need replacing, and a missed one would let the screen and the action disagree.
- **Rewrite `visible_to?`**: it has no caller and does not change lists or expansion.
