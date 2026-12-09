# SF-052: Permission override contract raised on the nil action Redmine passes

**Date**: 2026-12-09
**Feature**: specs/095-fix-anonymous-access (branch `095-fix-anonymous-access`)
**Artifact**: contracts/anonymous-access.md, research.md
**Category**: unconfirmed-assumption
**Related**: SF-029

## Feedback

Implementation found that the specified override turned a 401 into a 500 for an
anonymous request to `GET /queries/filter?type=UserQuery`. The user approved
passing `nil` to Redmine's `User#allowed_to?`.

## What the AI Wrote

`AnonymousUser#allowed_to?` asks `ai_helper_action?(action)` for every action,
and that method raises `ArgumentError` for anything but a Symbol or a Hash.

## Correction

The contract and research.md now state that the override calls `super` for a
`nil` action. `ai_helper_action?` itself is unchanged.

## Root Cause

The accepted types were taken from `Redmine::AccessControl.read_action?` without
reading what the callers of the overridden `User#allowed_to?` actually pass. The
caller check was left as an implementation task instead of being done while the
contract was written.

## Prevention

Before a contract adds a type check to an overridden or shared method, grep its
callers in the same step, including callers passing a variable, and check which
values (`nil` included) the original method accepts.

**Promoted to**: Not yet
