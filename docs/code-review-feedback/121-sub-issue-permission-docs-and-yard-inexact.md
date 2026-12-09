# CRF-121: Sub-issue permission YARD, ADR, wiki and tool description were inexact or incomplete

**Date**: 2026-12-09
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `091-fix-sub-issue-permission`
**Files**: lib/redmine_ai_helper/agents/issue_read_agent.rb, lib/redmine_ai_helper/tools/issue_update_tools.rb, docs/adr/077-sub-issue-creation-authorization.md, wiki/pages/sub-issue-creation-authorization.md, wiki/pages/tool-system-security.md
**Category**: doc-comment
**Related**: CRF-005, CRF-011, CRF-092, CRF-118

## Feedback

- `generate_sub_issues_draft` documented `@return [Issue[]]` and `@raise [PermissionDenied]` but returns the string `"Permission denied"`; the change added another return of it.
- ADR-077 said the `add_issues` condition is implied by the tracker condition without the closed-project case, which is covered by `manage_subtasks`.
- The wiki said the button matches Redmine's own add-subtask link, but that link checks `manage_subtasks` alone.
- `tool-system-security.md` still described the write checks without the new tracker and subtask checks or a link to the new page.
- The `parent_issue_id` tool description and the `create_new_issue` YARD did not mention `manage_subtasks` or the raised errors.

## Original Code

```ruby
# @return [Issue[]] An array of generated sub-issues. Not yet saved.
# @raise [PermissionDenied] if the issue is not visible to the user.
return "Permission denied" unless issue.visible?
```

## Fix

Corrected the YARD to `Array<Issue>, String`, listed the raised errors on `create_new_issue`, added the `manage_subtasks` requirement to the `parent_issue_id` description, narrowed the ADR and wiki statements, and linked the new wiki page from `tool-system-security.md` with its source ID.

## Root Cause

The AI copied a pre-existing YARD block and added a return path without rereading its tags, and described Redmine behaviour from memory instead of reading `app/views/issues/_subtasks.html.erb` and `Project#allows_to?`. It did not search the wiki for other pages that describe the same write checks.

## Prevention

When a change adds a return or raise to a method, reread its YARD tags against every return in the same step. Before a doc says Redmine "does the same", open the Redmine source for that element and quote what it checks. After adding a wiki page, grep the wiki for pages that describe the same area and link them.

**Promoted to**: Not yet
