---
title: Browser Requests Use Server-Generated URLs
type: decision
sources: [S082]
updated: 2026-12-16
---

# Browser Requests Use Server-Generated URLs

[ADR-088](../../docs/adr/088-browser-requests-use-server-generated-urls.md)
(issue #611): under a subdirectory deployment (e.g. `/redmine`), three browser
scripts built `/projects/...` URLs themselves, lost the prefix and got 404s.
Every URL a script requests is now generated in ERB with the Rails route helper
and handed over as a data attribute (S082). The LLM-link half of the same issue
is on [Root Path in LLM Link Instructions](./subdirectory-llm-link-root-path.md).

## The three URLs

| Script | ERB element and attribute | Helper |
|---|---|---|
| health report history refresh (`updateHealthReportHistory`) | `#ai-helper-health-report-history-container[data-history-url]` | `ai_helper_health_report_history_path(@project)` |
| sub-issue assignee reload (`loadAssignees`) | `.sub-issue-tracker-select[data-assignable-users-url]` (replaces `data-project-id`) | `ai_helper_assignable_users_path(id: @issue.project_id)` (numeric id kept) |
| wiki completion (`initializeWikiCompletion`) | `data-config.endpoint` of `#ai-helper-wiki-textarea-overlay` (`projectIdentifier` key removed) | with `params[:id]` → `..._with_page_path(project.identifier, page_name: params[:id])`, else the base path |

Route helpers add the prefix the way Redmine does for its own links. Measured
with `RAILS_RELATIVE_URL_ROOT=/redmine`: `project_wiki_page_path("p1","Foo")` →
`/redmine/projects/p1/wiki/Foo`. Passing the project from the server also ends
the guess from `window.location.pathname`, which misreads a prefix that itself
contains `/projects/` (S082).

## Gotchas

- **Page name is `params[:id]`, not `@page.title`.** `params[:id]` decoded is
  exactly what the server previously got as `params[:page_name]`; the title can
  differ (case-insensitive `Wiki#find_page`). No page name (wiki start page) →
  base endpoint, as before (S082).
- Helper generation cannot raise for a valid wiki request: Redmine's `:id` and
  the plugin's `:page_name` share Rails' default segment pattern, and
  `WikiPage` titles reject `,./?;|` and whitespace. The helper percent-encodes
  (`日本語:a@b` → `%E6%97%A5…`); tests compare the decoded value, not the
  spelling (S082).
- **A missing attribute throws.** If the element exists but the URL attribute
  (or `config.endpoint`) is missing or empty, the script throws an `Error`
  naming it — a template defect, not a runtime condition. Without it
  `fetch(undefined)` posted to a page-relative URL and the 404 was swallowed by
  `callCompletionAPI`'s `.catch`. Early returns (no container, empty tracker,
  no textarea) stay; a failed request still shows nothing for history and only
  logs for assignees (S082).
- **FR-007 audit**: a grep of `assets/javascripts/**` found no other URL built
  from `/`. One page-URL guess remained — `getProjectIdentifierFromUrl` in the
  new-issue completion — feeding a `project_identifier` body field the server
  never read (it takes the project from the route). It was deleted; `project_id`
  from `#issue_project_id` stays (S082).
- **Left alone, listed**: `buildDefaultRequestBody` decides "new issue" with
  `endpoint.includes('/new/')`, so a prefix containing `/new/` would also
  match; not changed because the extra `project_id` has no effect (S082).

## Alternatives rejected

A prefix from `<meta>`/a global or from `document.baseURI` (Redmine renders no
`<base>`) still builds `/` paths in the browser; keeping the `/wiki/` regex and
swapping only the prefix matches inside a prefix; returning silently on a
missing attribute hides a broken template (S082).

## Related

[Inline Completion Request Flow](./inline-completion-request-flow.md) ·
[Project Health Report](./health-report.md) ·
[Issue AI Features](./issue-ai-features.md) ·
[Plugin Overview](./plugin-overview.md)
