# SF-059: Stated the version page's spent-time permission without reading the view

**Date**: 2026-12-12
**Feature**: specs/102-fix-issue-data-visibility (branch `bugfix/102-fix-issue-data-visibility`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-008, SF-009, SF-017, SF-018

## Feedback

Found while planning and confirmed by the user: the spec's statement about
Redmine's version page was wrong. The user chose to keep the requirements
(FR-014, FR-017) on `view_time_entries` and to correct the background
statement.

## What the AI Wrote

> `VersionTools#version_info`: outputs `spent_hours` without a permission check
> (Redmine's version page shows spent time only when the user has
> `view_time_entries`).

## Correction

The background now says that the version API (`versions/show.api.rsb`) checks
`view_time_entries`, while the version page (`versions/show.html.erb`) uses the
stricter `User#allowed_to_view_all_time_entries?` (`view_time_entries` and a
role whose time-entry visibility is "all"). A clarification records that
`version_info` and the health report metrics use `view_time_entries`, as the
issue page and the version API do.

## Root Cause

The AI generalised from the issue page (`issues/show.html.erb`, which checks
`allowed_to?(:view_time_entries, @project)`) to the version page without
opening the version view. Redmine is not consistent here: the version HTML page
and the project overview total use `allowed_to_view_all_time_entries?`, the
version API and the issue page use `view_time_entries`. A grep for
`allowed_to_view_all_time_entries?\|allowed_to?(:view_time_entries` over
Redmine's `app/` would have shown the difference and turned it into a question
for the user at spec time.

## Prevention

When a spec cites a Redmine screen as the standard for a permission check,
grep Redmine's `app/` for every view (HTML and API) and controller that renders
the same value, name the check each one uses, and ask the user which one to
follow when they differ.

**Promoted to**: AGENTS.md
