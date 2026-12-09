---
title: Custom Commands
type: component
sources: [S002, S069]
updated: 2026-12-09
---

# Custom Commands

Reusable prompt shortcuts for the AI Helper chat. Define a command once, invoke
it by typing `/commandname` in the chat input; an autocomplete dropdown lists
available commands with descriptions (S002). Managed from the "Custom Commands"
tab on the AI Helper dashboard (S002).

## Scope and precedence

Three scope levels exist, resolved by this precedence when names collide (S002):

1. **User** (personal, visible only to you) — highest priority
2. **Project** (within a specific project)
3. **Global** (across all projects) — lowest priority

## Who can create, edit and delete

One rule, `AiHelperCustomCommand#permitted_for?`, decides creation, update, edit, delete and the form choices (S069):

- **Global**: the `manage_ai_helper_global_custom_commands` permission in any role of any project (`allowed_to?(..., global: true)`, like Redmine's project creation), or administrator. The built-in Non member role counts. No migration grants it, so after the upgrade only administrators manage global commands until a role gets it (S069).
- **Project**, and **user limited to a project**: `view_ai_helper` in that project (the module must be enabled and the project active, even for administrators) (S069).
- **User (common)**: any logged-in user (S069).
- A project-bound command is handled only from its own project's URL; another project\'s URL (where the user may use AI Helper) or a URL without a project gives 404, and 403 where the user may not use AI Helper (S069). Global and common user commands load from any URL (S069).
- A save is checked in the state it would have afterwards, so changing the type or scope needs permission for the new state; the check runs before validation and answers 403 (S069).
- Edit and delete: administrators, or the creator while still `permitted_for?`. Administrators are still refused for project-bound commands when the module is disabled or the project is closed or archived (S069).
- The form offers only the permitted types and scopes. The lists are unchanged; edit and delete links appear only for commands the user may edit (S069).
- A blank type, or a blank scope on a user command, is not judged for permission and ends in a validation error; a stored user command without a scope can still be repaired or deleted by its creator (S069).

Decision record: ADR-078 (S069).

## Template variables

Commands expand these variables for dynamic prompts: `{input}`, `{user_name}`,
`{project_name}`, `{datetime}` (S002). Expansion is handled by
`CustomCommandExpander` over `/command_name input` syntax; definitions are
stored in `AiHelperCustomCommand`.

## Related

- [Plugin Overview](./plugin-overview.md)
