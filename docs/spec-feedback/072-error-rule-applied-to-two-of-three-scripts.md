# SF-072: "Throw when the URL is missing" decided for two scripts, left out for the third

**Date**: 2026-12-16
**Feature**: specs/104-fix-subdirectory-urls (branch `bugfix/104-fix-subdirectory-urls`)
**Artifact**: research.md (R-003), spec.md (new FR-012), contracts/dom-url-attributes.md (C-3)
**Category**: scope-gap
**Related**: SF-070

## Feedback

A local AI review pointed out that the wiki completion script does not throw when
`data-config` has no `endpoint`: `fetch(undefined)` posts to a page-relative URL, the
404 is swallowed, and nothing is shown. The other two scripts throw an Error naming the
missing attribute. The user answered "fix everything; correct the spec where needed".

## What the AI Wrote

R-003: "When the element the script works on exists but its URL attribute is missing or
empty, the script throws an `Error` naming the attribute. The existing early returns
stay as they are: … no overlay container or no textarea (#3)." The decision named the
attributes of #1 and #2 only; for #3 it described only the early return.

## Correction

R-003 now states that for #3, an existing overlay and textarea with a missing or empty
`config.endpoint` throws an Error naming `endpoint`. FR-012 and a Clarifications entry
were added, and C-3 in the contracts mentions the guard.

## Root Cause

#3 reads its URL from a JSON key in `data-config`, not from a data attribute, so the
AI wrote the rule in terms of "attribute" and applied it to the two scripts that have
one. It did not restate the rule for the third script's equivalent input (a missing JSON
key), and the spec did not list the third case as either throw or out of scope.

## Prevention

When a spec states an error-handling rule for several call sites that share a purpose,
list every site and name its input (attribute, JSON key, parameter) in the rule. A site
whose input has a different form is written as its own row, with the same throw or an
explicit out-of-scope reason.

**Promoted to**: Not yet
