# ADR-081: Deny every AI Helper permission to the anonymous user

**Date**: 2026-12-09
**Status**: Accepted

## Context

Redmine treats every visitor who is not logged in as one anonymous user. If that
user holds an AI Helper permission, visitors can read, delete and continue each
other's conversations. The permission can come from the Anonymous role or from a
role given to the "Anonymous users" group as a member of a public project. The
second kind of role is an ordinary role that logged-in members hold too.

## Decision

- A module prepended to `AnonymousUser` makes `allowed_to?` return false for
  every permission, and every controller action, of the `ai_helper` module. The
  list is read from `Redmine::AccessControl`. Roles are not changed.
- An action that is neither a Symbol nor a Hash is passed to Redmine, which
  grants nothing for it. `QueriesController#filter` passes the `view_permission`
  of `UserQuery`, which is `nil`, and a String from another plugin must not
  raise for the anonymous user only.
- `PermissionChecker.data_access_condition` uses `1=0` in place of
  `Project.allowed_to_condition` for the anonymous user, because that method
  does not call `allowed_to?`.
- `view_ai_helper` gets `require: :loggedin`, so the settings screen of the
  Anonymous role no longer offers it.
- A migration removes a stored `view_ai_helper` from the Anonymous role. Rolling
  it back does nothing. Data owned by the anonymous user is kept.

## Consequences

- Sites that let anonymous visitors use AI Helper lose that ability.
- Logged-in users are unaffected: the module is not among their ancestors.
- A permission or action added to the `ai_helper` module is covered without
  another list.

## Alternatives considered

- Only `require: :loggedin` and the migration: leaves the roles of the
  "Anonymous users" group in effect.
- Prepend to `User` and test `anonymous?`: the module would run for every
  logged-in check.
- Patch `Role#allowed_to?`: a role does not know which user it is checked for.
- Drop the roles in `AnonymousUser#roles_for_project`: also removes permissions
  outside AI Helper.
- A login check in each controller and partial: misses the menu, helpers and
  models, and new call sites.
