---
title: Root Path in LLM Link Instructions
type: decision
sources: [S082]
updated: 2026-12-16
---

# Root Path in LLM Link Instructions

Part of [ADR-088](../../docs/adr/088-browser-requests-use-server-generated-urls.md)
(issue #611): the prompts told the LLM to write Redmine links as paths starting
with `/`, so links in LLM output lost the subdirectory prefix. See
[Browser Requests Use Server-Generated URLs](./browser-requests-server-generated-urls.md)
for the script half (S082).

## Verification first

Eight features show LLM output on a Redmine screen (chat, issue/wiki summary,
reply draft, sub-issues, health report, comparison, stuff-to-do). They were run
three times each on a `/redmine` server with a real LLM, before any change. A
feature counts as broken if any run has an internal link without the prefix.
Chat (2 of 3 runs), reply drafts and sub-issues (every run) were broken; the
other five take no user input and emitted no internal link. After the fix every
link on `/redmine` carried the prefix and root links were unchanged. The
re-check covered chat, reply drafts and sub-issues only (S082).

## The fix

- `base_agent/system_prompt` and `leader_agent/system_prompt` (en and ja) take a
  `root_path` variable; the base rule says "only specify the path starting with
  `{root_path}`" and the leader example becomes `{root_path}projects/…` (S082).
- Value: `Rails.application.routes.url_helpers.home_path` — the object the
  tools use (`BaseTools::ROUTE_HELPERS`), so prompts and tool results share one
  prefix. Filled in `BaseAgent#system_prompt` and `SystemPrompt#fixed_prompt`;
  it is constant per process, so the cache-friendly fixed part stays equal
  across requests (see [Prompt Caching](./prompt-caching.md)) (S082).
- A same-cause grep found the instruction also in `wiki_agent/backstory` and
  `version_agent/backstory` (en and ja); both take `root_path` via the new
  `BaseAgent#root_path`. That backstory change is not verified with a live LLM
  (S082).
- Root deployment: `home_path` is `/`, so rendered prompts are byte-identical
  to before (S082).

## Gotcha

Unlike route helpers in ERB (request `SCRIPT_NAME`), `home_path` outside a
request depends on `config.relative_url_root` (`RAILS_RELATIVE_URL_ROOT`). A
deployment mounted only with `Rack::URLMap` and no setting gets `/` in the
prompts; Redmine needs the setting for its session cookie path anyway (S082).

## Alternatives rejected

Rewriting `href`s in rendered HTML needs the same rule in Ruby (`md_to_html`)
and JavaScript (`AiHelperMarkdownParser`) and cannot reach text saved into
issues/journals (reply drafts, sub-issues). Rewriting the Markdown before
display or save needs a heuristic for which `/...` is internal and whether a
prefix exists. Both stay available if unprefixed links reappear; escalate to
the user first (S082).

## Related

[Multi-Agent Architecture](./multi-agent-architecture.md) ·
[BaseAgent LLM Calls](./base-agent-llm-calls.md) ·
[Issue AI Features](./issue-ai-features.md)
