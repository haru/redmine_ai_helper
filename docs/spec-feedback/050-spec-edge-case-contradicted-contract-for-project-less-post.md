# SF-050: Spec edge case contradicted the contract for a project command sent without a project

**Date**: 2026-12-09
**Feature**: specs/092-fix-custom-command-permission (branch `092-fix-custom-command-permission`)
**Artifact**: spec.md
**Category**: other
**Related**: SF-048

## Feedback

A review found that spec.md said a project command posted outside a project ends in a validation error at save, while research R-003 and the contract (row 7) answer 403. The user asked for all review findings to be fixed.

## What the AI Wrote

"Sent directly, it ends in a validation error at save, as before (there is no project)."

## Correction

spec.md now says 403 and does not create the command, matching the contract. spec.md, research R-007 and the contract also state that a blank type, or a blank scope on a user command, is not judged and ends in a validation error.

## Root Cause

The edge case was written from the old behaviour before the authorization rule was designed, and was not re-read after the contract was written. The category is `other`: two artifacts of the same feature disagreed.

## Prevention

After writing a contract or research decision that changes an outcome, search spec.md for every edge case that states that outcome and make them agree. List blank and nil values of each enum in the edge cases.

**Promoted to**: Not yet
