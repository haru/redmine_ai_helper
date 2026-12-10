# SF-053: Let the routing error through without reading what its message contains

**Date**: 2026-12-10
**Feature**: specs/097-fix-activity-event-url (branch `097-fix-activity-event-url`)
**Artifact**: research.md, contracts/list_project_activities_tool.md
**Category**: unconfirmed-assumption
**Related**: SF-029, SF-031

## Feedback

A local AI review found that the specified un-rescued `UrlGenerationError` exposes record columns; the user asked for all findings to be fixed.

## What the AI Wrote

research.md R-002 stated that the routing error is raised as is, without rescue.

## Correction

R-002 and data-model.md now require the message to be replaced with one without record columns, raising the same class with no cause.

## Root Cause

Only the exception class was checked. The message was not read although the feature exists to keep records out of the output.

## Prevention

For each exception a spec lets through, record what its message contains for the feature's problem input.
