# SF-070: Audit requirement phrased by the symptom missed a site with the same cause

**Date**: 2026-12-16
**Feature**: specs/104-fix-subdirectory-urls (branch `bugfix/104-fix-subdirectory-urls`)
**Artifact**: spec.md (Clarifications, Edge Cases, FR-007, new FR-011)
**Category**: scope-gap
**Related**: SF-003, SF-007, SF-015

## Feedback

During `/speckit-plan`, the FR-007 audit found
`AiHelperAutoCompletion#getProjectIdentifierFromUrl` (`ai_helper_auto_completion.js`).
For the new-issue description completion, when the project select is empty, it reads
`/projects/<identifier>` from the page URL and sends it as `project_identifier` in the
request body. Under a prefix that itself contains `/projects/<name>` it reads the wrong
identifier. The AI reported it as out of scope; the user answered "add it". After the AI
confirmed that `AiHelperController#suggest_completion` never reads `project_identifier`
or `project_id` (the project comes from the route `:id`), the user chose to delete only
the page-URL guess and the `project_identifier` send, and to keep `project_id`.

## What the AI Wrote

- Edge Cases: "If the subdirectory name contains `projects` … the current processing
  looks for `/projects/<identifier>` in the page URL … After the fix, use the correct
  project URL without guessing the project from the page URL" — stated only for the
  three URL-building features.
- FR-007: "Confirm that the plugin's browser code has no place, other than the three of
  FR-001–FR-003, that builds a Redmine URL without the prefix."

## Correction

- Clarifications: two Q/A entries (add the new-issue completion; delete only the URL
  guess and `project_identifier`).
- Edge Cases: the new-issue completion with an empty project select no longer sends
  `project_identifier`; the completion result does not change.
- FR-011: the new-issue completion must not guess the project identifier from the page
  URL; the guess and the `project_identifier` send are deleted; `project_id`, the
  endpoint and the other body fields are unchanged.

## Root Cause

The investigation memo listed sites that build `/projects/...` URLs, and the AI wrote
the audit requirement (FR-007) in the same terms: URL construction. The spec itself
named a second cause — reading the deployment-dependent page URL
(`location.pathname`) to find the project — but the AI did not grep for that cause
across the browser code while writing the spec. The audit was defined by the symptom
of the reported bug instead of by each cause the spec identified, so a site with the
same cause but a different symptom fell outside it and was found only at plan time.

## Prevention

When a spec names the cause of a bug, grep the codebase for every occurrence of that
cause (not only of the reported symptom) before finalizing the spec. If the spec
names more than one cause, grep each one. List every hit in the spec, either in scope
or explicitly out of scope with the user's answer; phrase any audit requirement by the
cause.

**Promoted to**: AGENTS.md
