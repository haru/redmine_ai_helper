# ADR-088: Browser requests use server-generated URLs

**Date**: 2026-12-16
**Status**: Accepted

## Context

Three browser scripts built Redmine URLs themselves from `/projects/...` and
dropped the subdirectory prefix of a deployment such as `/redmine` (issue #611):
the health report history refresh, the sub-issue assignee reload and the wiki
completion endpoint. On such a deployment the requests got 404 and the screen
did not update. The health report history refresh guessed the project, and the
wiki completion guessed the page name, from `window.location.pathname`, which
misreads a prefix that itself contains `/projects/<name>`. A fourth script, the
new-issue completion, read the project from the page URL into a request field
the server never used. Separately, the system prompts told the LLM to write
Redmine links as paths starting with "/", so links in LLM output could also
lose the prefix.

## Decision

- Every URL a script requests is generated in ERB with the Rails route helper
  (which adds the prefix the same way Redmine does for its own links) and passed
  to the script through a data attribute or the existing `data-config` JSON:
  - `#ai-helper-health-report-history-container[data-history-url]`
  - `.sub-issue-tracker-select[data-assignable-users-url]` (replaces
    `data-project-id`; the path keeps the numeric project id)
  - `#ai-helper-wiki-textarea-overlay` `data-config.endpoint` (the
    `projectIdentifier` key is removed). The page name is `params[:id]` of the
    wiki request, the value the server read before from the browser URL.
- The scripts use the attribute as is. They no longer read
  `window.location.pathname` to find the project or the page.
- An element that exists but lacks the URL attribute is a template defect: the
  script throws an `Error` naming the attribute (for the wiki completion, the
  `endpoint` key of `data-config`). The existing early returns
  (no container, empty tracker, no textarea) stay. A failed request still shows
  nothing in the history refresh and only logs in the assignee reload.
- The link instructions of the prompts carry the root path.
  Verification with a real LLM on a `/redmine` deployment (research-fr009-results.md)
  showed that chat, issue reply drafts and sub-issue generation wrote internal
  links without the prefix, because `base_agent/system_prompt` said to start
  the path with "/" and `leader_agent/system_prompt` gave `/projects/...` as
  the example. Both templates (en and ja) now take `root_path`, passed by
  `BaseAgent#system_prompt` and `SystemPrompt#fixed_prompt` as
  `Rails.application.routes.url_helpers.home_path` (the same helpers the tools
  use). A grep of the prompt templates found the same instruction in the
  `wiki_agent/backstory` and `version_agent/backstory` templates (en and ja),
  which now take `root_path` too, through `BaseAgent#root_path`. On a root
  deployment `root_path` is `/`, so the rendered prompts are identical to
  before. The value is in the fixed part of the prompt and does not change
  between requests. Unlike route helpers in ERB, which use the request's
  `SCRIPT_NAME`, `home_path` outside a request depends on
  `config.relative_url_root` (`RAILS_RELATIVE_URL_ROOT`); a deployment that
  mounts Redmine only with `Rack::URLMap` and leaves it unset gets `/` in the
  prompts. Redmine itself needs that setting for its session cookie path, so it
  is expected to be set.
- `AiHelperAutoCompletion#getProjectIdentifierFromUrl` and the
  `project_identifier` field of the new-issue completion body are deleted; the
  server takes the project from the route and reads neither value.

## Consequences

- Requests made by the browser scripts are correct under any prefix, including
  one that contains `/projects/`; a root deployment sends the same paths as
  before. This covers the three scripts above, not links the LLM writes (those
  depend on the prompt and `config.relative_url_root`, see Decision).
- A new script that needs a Redmine URL gets it from ERB; building a `/` path
  in JavaScript is not allowed.
- `data-project-id` and `projectIdentifier` are gone; nothing else read them.

## Alternatives Considered

- **Prepend a prefix read from a `<meta>` tag or a global in JavaScript**: still
  builds `/` paths in the browser.
- **Read `document.baseURI` or `<base>`**: Redmine renders no `<base>` element.
- **Keep parsing the page name in JavaScript and replace only the prefix**: the
  `/wiki/` pattern also matches inside a prefix.
- **Return silently when the URL attribute is missing**: hides a broken
  template.
- **Rewrite the `href` of links in rendered HTML**: the same rule would be
  needed in Ruby (`md_to_html`) and in JavaScript (`AiHelperMarkdownParser`),
  and it cannot reach text saved into issues or journals and rendered later by
  Redmine core (issue reply drafts, sub-issue descriptions).
- **Rewrite links in the Markdown text before display or save**: it must decide
  which `/...` paths are Redmine-internal and whether a prefix is already
  present, which adds a heuristic to every output path.
  Both rewriting options were rejected for these structural reasons. They stay
  available if links without the prefix appear again after the prompt change
  (research R-006 Escalation); the re-check covered V1, V4 and V5 only.
