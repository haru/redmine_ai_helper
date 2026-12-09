# CRF-129: Issue write authorization docs claimed a check could never fail alone and named the wrong cause

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `093-fix-issue-update-visibility`
**Files**: docs/adr/079-issue-write-tools-authorization.md, wiki/pages/issue-write-tools-authorization.md, wiki/pages/tool-system-security.md, lib/redmine_ai_helper/tools/issue_update_tools.rb
**Category**: doc-comment
**Related**: CRF-092, CRF-121, CRF-126

## Feedback

- ADR-079 and the wiki said the `safe_attribute?("status_id")` half of the status check "cannot fail on its own" and was defence in depth.
  - It does fail alone. `new_statuses_allowed_to` uses roles with `add_issues` or `edit_issues` (`Role#consider_workflow?`), but `status_id` also needs `attributes_editable?`.
  - The claim was not in research.md.
- The `create_new_issue` YARD `@raise` listed only the 091 checks, and `update_issue` had none.
- `tool-system-security.md` said write tools call `accessible_project?` first; `update_issue` now checks visibility first.
- The parent error and comment named `manage_subtasks` when the cause could be missing edit rights or a read-only rule.
- A second sentence on `validate_relations!` was stale.
- The wiki table left out derived priority and done ratio, and `set_own_issues_private`.

## Original Code

```markdown
- The `safe_attribute?("status_id")` part of the status check cannot fail on its own: Redmine refuses
  to store a workflow rule for `status_id`, so `new_statuses_allowed_to` already decides.
```

## Fix

- The ADR and wiki now describe the add_issues + add_issue_notes case, and a test drives it.
- The YARD lists every refusal.
- `tool-system-security.md` links the new page and cites S070.
- A parent refused for another reason gets its own `parent_issue_id ... is not allowed` message.

## Root Cause

The AI reasoned from one fact: no workflow rule can exist for `status_id`. From that it concluded the branch was unreachable. It did not read how `new_statuses_allowed_to` picks roles, and it did not try removing the condition and running a test. It also did not grep the wiki for other pages describing the write checks.

## Prevention

Before a doc or comment says a condition is redundant, unreachable or "defence in depth":
- remove the condition and run the tests;
- read each Redmine method on both sides for the role and permission set it uses;
- write the claim only if both show it, and name the Redmine methods (not line numbers, which change between Redmine versions).

When a change reorders checks, grep `wiki/` for pages that state the order.

**Promoted to**: AGENTS.md
