---
title: Plugin Overview
type: concept
sources: [S002, S003, S005, S013, S014, S033, S036, S042, S043, S044, S074, S081, S082]
updated: 2026-12-16
---

# Plugin Overview

Redmine AI Helper adds an AI chat sidebar and AI-assisted features to Redmine
(≥ 6.0), backed by a [multi-agent architecture](./multi-agent-architecture.md)
over RubyLLM (S002, S005). This page is the hub linking the wiki's topic pages.

## What it does

- **[Chat sidebar](./chat-sidebar.md)** for questions, explanations, and
  project-related tasks (S002, S013).
- **[Issue AI features](./issue-ai-features.md)** — summarization, comment-draft
  generation, subtask generation, inline description/wiki completion (accept with
  TAB), typo checking, assignee suggestion, and to-do suggestions (S002, S014).
- **[Custom Commands](./custom-commands.md)** — reusable `/command` prompt
  shortcuts (S002).
- **[Project Health Report](./health-report.md)** with history and a REST API
  (S002).
- **[Chat Channel Gateway](./chat-channel-gateway-architecture.md)** — interact
  from external chat tools like Slack/Discord (S002).
- **[Multi-modal File Support](./multi-modal-file-support.md)** — analyze image,
  document, code, and audio attachments (S002).
- **[MCP Integration](./mcp-integration.md)** — both consume external MCP
  servers and expose Redmine itself as one (S002).
- **[RubyLLM 2.1 Migration](./ruby-llm-2-1-migration.md)** — RubyLLM 2.1, its
  built-in MCP client, and the Ruby 3.2+ requirement (S042).
- **[Prompt Caching](./prompt-caching.md)** — Anthropic profiles cache the
  system prompt, tools and history via a split system prompt; per-profile
  `prompt_caching_enabled` setting (default on) (S043).
- **[Web Search & Citations](./web-search-citations.md)** — an admin-enabled
  `WebSearchAgent` answers from the web on OpenAI/Anthropic/Gemini profiles and
  shows provider-returned sources under the answer; default off (S044).
- **[Vector Search](./vector-search.md)** via Qdrant — powers similar-issue and
  duplicate-issue detection (S002).
- **[Log File Access](./log-file-access-tools.md)** — administrators can tail
  and search the Redmine and AI Helper logs from chat or MCP, once the
  "Allow log access" setting (default off) is enabled (S036).

## Configuration essentials

- **Model profiles**: configured on the AI Helper admin settings page; each has
  type (OpenAI/Anthropic/etc. — OpenAI or Anthropic strongly recommended),
  name, access key, model name, temperature (S002).
- **[Think model](./think-model.md)** (optional): a separate model profile for
  deeper-reasoning tasks such as health-report generation and issue-reply
  drafting; when unset, all tasks use the standard profile (S002, S003).
- **Enablement**: AI Helper is a per-project module (Modules tab) gated by role
  permissions such as `view_ai_helper` (S002). An instance-wide **[all-projects
  data-access scope](./all-projects-data-access-scope.md)** setting (default
  off) can let data access reach module-disabled projects too, via standard
  Redmine permissions — UI display and chat-gateway entry stay module-gated
  either way (S033).
- **Subdirectory deployment** (e.g. `/redmine`): browser requests use ERB-generated URLs and prompts carry the root path from `RAILS_RELATIVE_URL_ROOT` — see [Browser Requests Use Server-Generated URLs](./browser-requests-server-generated-urls.md) and [Root Path in LLM Link Instructions](./subdirectory-llm-link-root-path.md) (S082).
- **Deployment note**: behind Nginx, SSE streaming needs specific proxy
  settings — see [Nginx SSE Proxy](./nginx-sse-proxy.md) (S002).

## Development

- **[Finding Row-Order Dependent Tests](./row-order-dependent-tests.md)** — how
  to expose tests that rely on unordered query results (S074).
- **[E2E Redmine Isolation](./e2e-redmine-isolation.md)** and
  **[E2E Test Execution Model](./e2e-test-execution-model.md)** — the local
  Playwright suite against real LLM providers (S081).

## Caveat

AI responses may not be fully accurate; users should verify AI-provided
information at their own discretion (S002).
