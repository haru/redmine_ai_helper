# SF-060: Put the version's estimated hours out of scope without checking which issues the sum includes

**Date**: 2026-12-12
**Feature**: specs/102-fix-issue-data-visibility (branch `bugfix/102-fix-issue-data-visibility`)
**Artifact**: spec.md
**Category**: unconfirmed-assumption
**Related**: SF-059, SF-017

## Feedback

A code review found that `version_info` returns `Version#estimated_hours`, the sum over every fixed issue, while Redmine's version page and API sum `visible_fixed_issues`. The spec had put `estimated_hours` out of scope.

## What the AI Wrote

> 予定工数(`estimated_hours`)は、Redmine 7.0.3 に閲覧権限がなくチケット画面でも常に表示されるため、対象外。

## Correction

Assumptions keep the field's display ungated but say that the `version_info` total must not include issues the viewer cannot see, and FR-021 requires `version.visible_fixed_issues.estimated_hours`. A clarification records the change.

## Root Cause

The AI decided scope from "the field has no permission" and did not ask what set of records the number aggregates. SF-059 had already shown that the version views differ; the same `versions/show.api.rsb` block that was read for `spent_hours` also contains `visible_fixed_issues.estimated_hours`, which was not noticed.

## Prevention

When a spec puts a returned value out of scope, state the record set it aggregates and compare it with the set the cited Redmine view renders (`visible_*` scopes); write the field as out of scope only for its permission, and list a differing aggregate as a requirement.

**Promoted to**: Not yet
