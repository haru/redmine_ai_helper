# ADR-076: Limit chat conversation access to the owner, with administrators exempt

**Date**: 2026-12-08
**Status**: Accepted

## Context

A chat conversation belongs to one user. The web UI reaches a conversation by ID in three places: loading it, deleting it, and reading the displayed conversation from the session. All three looked the conversation up by ID alone, without checking its owner. All three need the same access rule.

## Decision

- All three paths look the conversation up through `AiHelperConversation.visible(user)`: the user's own conversations, or every conversation for an administrator.
- The admin rule follows Redmine core, where `User#allowed_to?` returns true for administrators before any role check (`app/models/user.rb:789`) and `Project.allowed_to_condition` has a `user.admin?` branch (`app/models/project.rb:209`). An administrator who loads another user's conversation can also post to it.
- Another user's conversation is treated exactly like a missing one. Load and delete raise `ActiveRecord::RecordNotFound` (404), and a session ID starts a new conversation.
- The history list stays limited to the user's own conversations, also for administrators.
- The chat channel (Slack/Discord) lookup does not go through these paths and is unchanged.

## Consequences

- Positive: the rule, including the admin branch, is written in one place and tested at model level.
- Positive: both "not yours" and "does not exist" go through the same query and the same exception, so the responses cannot differ.
- Negative: a new path that finds a conversation by an ID from the request or the session has to use the scope; nothing enforces it.

## Alternatives Considered

- **A private controller method**: behaves the same, since all three callers are in one controller, but departs from Redmine's `visible` scope convention and the admin branch could not be tested at model level.
- **Check the owner after the lookup and call `render_404`**: builds the 404 on a different path from a missing ID, so matching responses would have to be guaranteed separately.
- **Rescue `ActiveRecord::RecordNotFound` and `render_404`**: changes the existing response for a missing ID (`public/404.html`) and the existing tests.
- **Respond with 403**: reveals that the conversation exists.
