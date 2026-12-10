# SF-054: Gave a reason that also applied to the chosen call, and a path wording that contradicted the measurement

**Date**: 2026-12-10
**Feature**: specs/097-fix-activity-event-url (branch `097-fix-activity-event-url`)
**Artifact**: research.md, contracts, data-model.md, tasks.md
**Category**: unconfirmed-assumption
**Related**: SF-008

## Feedback

A local AI review found that R-002's reason for calling `event_url` without arguments is false, and that "relative to the Redmine root" is wrong under a sub-URI; the user asked for all findings to be fixed.

## What the AI Wrote

A Proc returning a String fails only when arguments are passed; the path is "relative to the Redmine root".

## Correction

R-002 states that Procs and Symbols merge either way. The wording is now a path on this Redmine host including any sub-URI prefix.

## Root Cause

The merge branches were read but the empty-Hash default was not applied to them, and the wording was not compared with the result measured in R-003.

## Prevention

When a reason rejects an alternative, run the same input through the chosen one; compare user-visible wording with every measured result.
