# SF-048: Kept admins under the conversation owner restriction, unlike Redmine's admin access

**Date**: 2026-12-08
**Feature**: specs/090-fix-conversation-owner-check (branch `090-fix-conversation-owner-check`)
**Artifact**: spec.md (FR-004, User Stories 1 and 2, Edge Cases, SC-001 to SC-003, Assumptions)
**Category**: convention-unknown
**Related**: SF-038

## Feedback

The user pointed out that in Redmine an administrator can see any issue regardless of role settings, and said the fix should follow that: administrators should be able to load and delete any user's AI chat conversation.

## What the AI Wrote

> FR-004: FR-001〜FR-003 の判定は、管理者にも同じように適用しなければならない。
> (Assumptions) 管理者も対象: Redmine の画面には、他のユーザーの AI チャット会話を閲覧・管理する機能がない。会話はユーザー個人のものとして扱われているため、管理者にも例外を設けない。

English translation:

> FR-004: The checks of FR-001 to FR-003 must apply to administrators in the same way.
> (Assumptions) Administrators are included: Redmine has no screen for viewing or managing other users' AI chat conversations. Conversations are treated as personal to each user, so there is no exception for administrators.

This means the owner check also applied to administrators, so they could not load or delete other users' conversations.

## Correction

FR-004 now exempts administrators from the owner restriction. It cites Redmine core: `User#allowed_to?` returns true for admins before any role check (`app/models/user.rb:789`), and `Project.allowed_to_condition` has a `user.admin?` branch (`app/models/project.rb:209`). Admin acceptance scenarios were added to User Stories 1 and 2. SC-001 to SC-003 now apply to non-admin users, and SC-005 was added for admins. The Edge Cases state that an admin who loads another user's conversation can keep posting to it, and that the history list still shows only the admin's own conversations.

## Root Cause

The AI decided the admin policy from two facts about the plugin: there is no admin UI for other users' conversations, and conversations are personal. It did not check how Redmine core treats administrators when it restricts access to data. Admins bypass role checks throughout Redmine (`allowed_to?`, `visible_condition`). Because the spec is an authorization fix, how Redmine itself scopes admin access was the convention to follow. The AI settled the policy in Assumptions and only flagged it in the report, instead of writing it from Redmine's behaviour or asking.

## Prevention

When a spec adds or changes an access restriction, read how Redmine core treats administrators for the closest equivalent check (`User#allowed_to?`, the model's `visible?` / `visible_condition`, `editable_by?`), cite it, and write the admin rule to match. If the spec deviates from that, ask the user before writing it.

**Promoted to**: Not yet
