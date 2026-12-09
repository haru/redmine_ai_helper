---
title: Conversation Access Scope
type: decision
sources: [S067, S072]
updated: 2026-12-09
---

# Conversation Access Scope

Who can reach a chat conversation from the web UI (ADR-076, S067). Part of the
[AI Chat Sidebar](./chat-sidebar.md).

## Rule

- Load, delete and the session lookup (`find_conversation`) all go through
  `AiHelperConversation.visible(user)`: the user's own conversations, or all for
  an administrator, as Redmine core treats admins (S067).
- Another user's conversation is treated like a missing one: load and delete
  raise `ActiveRecord::RecordNotFound` (404), and a session ID starts a new
  conversation (S067).
- An admin who loads another user's conversation can post to it. The history
  list stays own-only, also for admins (S067).
- The scope takes the user explicitly. An implicit `User.current` could differ
  from the controller's `@user` without a test noticing (S067).

## Anonymous user

The owner scope cannot separate visitors who are not logged in: they are all the
one anonymous user. So that user holds no AI Helper permission at all
(ADR-081, S072).

- `AnonymousUser#allowed_to?` is overridden to answer false for the permissions
  and controller actions of the `ai_helper` module, through the Anonymous role
  and through roles of the "Anonymous users" group. Logged-in users never run it
  (S072).
- Anything but a Symbol or a Hash goes to Redmine, such as the `nil`
  `view_permission` of `UserQuery` that `QueriesController#filter` passes
  (S072).
- `Project.allowed_to_condition` does not call `allowed_to?`, so
  `PermissionChecker.data_access_condition` denies the anonymous user itself
  (S072).
- `view_ai_helper` requires login, and a migration removes it from the Anonymous
  role. Existing data of the anonymous user is kept (S072).

## Not affected

`chat` re-reads the conversation that `find_conversation` already checked, and
the chat channel (Slack/Discord) resolves conversations from its channel binding
(S067).

## Gotchas

- Nothing enforces the scope: a new path that finds a conversation by an ID from
  the request or session has to use it (S067).
- Redmine's test environment answers with the detailed exception page. To compare
  the "not yours" and "missing" responses, set
  `action_dispatch.show_detailed_exceptions` to `false` for the test, and request
  the same ID before and after deleting the record, because the exception message
  contains the ID (S067).

## Rejected alternatives

- A private controller method: departs from Redmine's `visible` scope convention,
  and the admin branch could not be tested at model level (S067).
- Check the owner after the lookup and call `render_404`: a second 404 path whose
  match with a missing ID needs its own guarantee (S067).
- Rescue `RecordNotFound` and `render_404`: changes the existing response for a
  missing ID (S067).
- Respond with 403: reveals that the conversation exists (S067).
