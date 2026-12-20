# Wiki Lint Report — 2026-12-16

Mechanical fixes applied: none needed (`index-drift` and `links` are clean). Other findings are reported only.

| # | Check | Severity | Page | Finding | Suggested fix |
|---|-------|----------|------|---------|---------------|
| 1 | citations | structural | issue-ai-features.md | 699 words, over the 600-word rule. | Fixed: the inline completion section moved to `issue-inline-completion.md`; now 543 and 214 words, linked both ways and listed in `INDEX.md`. |
| 2 | citations | structural | chat-sidebar.md | Body cites `S038` (line 64, server-rendered report history), but frontmatter `sources` did not list it. | Fixed: S038 added to `sources`; the citation matches S038's pages (health-report-markdown-rendering.md). |
| 3 | stale | semantic | classic-script-testing-strategy.md, js-coverage-ratchet-policy.md, js-test-convention.md, mcp-listen-rejection.md, completion-suppression-scope.md | Checked against the code on 2026-12-16: file count and `ai_helper.js` path, coverage threshold (now 97), Vitest version, `handle_subscriptions_listen` signature, `clearSuggestion` location. | Fixed: each page now states the current value (historical wording kept, marked as an update), `updated` set to 2026-12-16. |
| 4 | stale | semantic | (not a page) | `Gemfile` pins `mcp ~> 1.13.0` but `Gemfile.lock` has 1.11.0. | Not a wiki issue; check the Gemfile / Gemfile.lock mismatch in the repository. |

## Stale pages verified against the code, no drift found (2026-12-16)

nginx-sse-proxy (README directives match), chat-history-apis (Slack/Discord params, `HISTORY_PAGE_LIMIT` 200/100, scopes in `docs/slack_gateway_setup.md`, display-name keys), chat-context-import (constants 48/20/20,000, `last_imported_message_key`, `history_unavailable`), discord-message-content-intent (`GATEWAY_INTENTS = 37376`, close code 4014 fatal), think-model (validation, `think_chat` in `ProjectAgent` and `IssueReadAgent`), inbound-adapter-development (methods, route, reference test exist), public-url-scope (route exists), all-projects-data-access-scope and all-projects-scope-effects (`data_accessible?`, `data_access_condition`, `vector_scope_projects`, status constant), search-issues-cross-project-scoping (uses `data_access_condition`), wiki-tools (`parent` format, `parent_title`), mcp-listen-rejection-1-4-0-fix (only `handle_subscriptions_listen` overridden). Their `updated` dates were not touched; verified claims are not re-ingested.

## Checks with no findings

- **index-drift** — 98 pages, all in `INDEX.md`; no dangling entries.
- **links** — no broken relative links; all cited S-ids exist in `sources.md` (81 sources).
- **orphans** — none; both new S082 pages are linked from five other pages.
- **contradictions** — no `> ⚠ conflict:` markers.
