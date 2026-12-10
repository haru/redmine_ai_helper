---
title: Anonymous User Access
type: decision
sources: [S072]
updated: 2026-12-09
---

# Anonymous User Access

The anonymous user holds no AI Helper permission at all (ADR-081, S072). Redmine
treats every visitor who is not logged in as that one user, so the owner check
in [Conversation Access Scope](./conversation-access-scope.md) cannot separate
visitors from each other (S072).

## How it is enforced

- `AnonymousUser#allowed_to?` is overridden to answer false for the permissions
  and controller actions of the `ai_helper` module. The list is read from
  `Redmine::AccessControl`, so permissions added later are covered (S072).
- It applies to the Anonymous role and to roles of the "Anonymous users" group.
  Logged-in users never run it (S072).
- `view_ai_helper` requires login, and a migration removes it from the Anonymous
  role. Existing data of the anonymous user is kept (S072).

## Gotchas

- Anything but a Symbol or a Hash must go to Redmine, which grants nothing for
  it. `QueriesController#filter` passes the `nil` `view_permission` of
  `UserQuery`, and raising there turns a 401 into a 500 (S072).
- `Project.allowed_to_condition` does not call `allowed_to?`, so
  `PermissionChecker.data_access_condition` denies the anonymous user itself.
  With "Target all projects", projects with the module disabled are still
  selected, as `data_accessible?` allows them (S072).
- The roles of the "Anonymous users" group are ordinary roles that logged-in
  members hold too, so removing permissions from them is not an option (S072).

## Rejected alternatives

- Only `require: :loggedin` and the migration: leaves the "Anonymous users"
  group roles in effect (S072).
- Prepend to `User` and test `anonymous?`: runs on every logged-in check (S072).
- Patch `Role#allowed_to?`: a role does not know which user it is checked for
  (S072).
- Drop the roles in `AnonymousUser#roles_for_project`: also removes permissions
  outside AI Helper (S072).
- A login check in each controller and partial: misses the menu, helpers, models
  and new call sites (S072).
- A constant list of permission and controller names: has to be kept in step with
  `init.rb` (S072).
