# Architecture Decision Records

This directory contains Architecture Decision Records (ADRs) for the Redmine AI Helper plugin.

## What is an ADR?

An ADR documents a significant architectural decision: what was decided, why, and what alternatives were considered.

## When to write an ADR

Write an ADR when you:
- Introduce a new architectural pattern or component boundary
- Choose a key library or external service
- Make a non-obvious trade-off that future maintainers might question
- Deliberately deviate from framework defaults or project conventions

When unsure, ask the user before proceeding.

## Rules

- **Append-only**: never modify or delete past ADRs. Add a new ADR to supersede an old one.
- **English only**: all ADR content must be written in English.
- **Numbered sequentially**: use the format `NNN-short-title.md` (e.g., `001-use-ruby-llm.md`).

## Template

Copy the template below for each new ADR:

```markdown
# ADR-NNN: Title

**Date**: YYYY-MM-DD
**Status**: Proposed | Accepted | Superseded by ADR-NNN

## Context

Describe the problem or situation that requires a decision.

## Decision

State the decision clearly.

## Consequences

List the positive and negative consequences of this decision.

## Alternatives Considered

Briefly describe alternatives that were rejected and why.
```

## Index

| ADR | Title | Status |
|-----|-------|--------|
| [001](./001-qdrant-payload-index-strategy.md) | Auto-create Qdrant payload indexes for filtered fields | Proposed |
| [002](./002-vector-scope-by-ai-helper-module.md) | Scope vector data registration to projects with ai_helper module enabled | Proposed |
| [003](./003-vector-target-project-selection.md) | Select which projects are registered in the vector database | Proposed |
| [004](./004-structured-output-native-and-fallback.md) | Two-tier structured output — native API schema enforcement with a prompt-based fallback pipeline | Proposed |
| [005](./005-write-tool-classification-for-read-only-mode.md) | Write-tool classification via a `define_function` DSL attribute for read-only mode | Proposed |
| [006](./006-chat-channel-gateway-architecture.md) | External chat tool gateway with Socket Mode and a serialized worker | Accepted |
| [007](./007-discord-adapter-connection-design.md) | Discord adapter connection design | Accepted (intent choice in decision 1 superseded by ADR-009) |
| [008](./008-chat-channel-context-import.md) | Chat channel conversation context import | Accepted (decision 7 superseded by ADR-009) |
| [009](./009-discord-message-content-intent-required.md) | Require the Discord MESSAGE_CONTENT intent in Identify | Accepted |
| [010](./010-chat-channel-issue-link-rendering.md) | Render issue references as links on the shared gateway send path | Accepted (Slack link format superseded by ADR-055) |
| [011](./011-reset-i18n-locale-between-tests.md) | Reset `I18n.locale` before every test | Accepted |
| [012](./012-slack-only-scope-for-websocket-transport-fixes.md) | Scope the WebSocket transport fixes to the Slack adapter, leaving the same latent defects in Discord | Accepted (scope decision superseded by ADR-014) |
| [013](./013-slack-receive-inactivity-liveness-detection.md) | Replace Slack's self-initiated ping/pong-count liveness check with receive-inactivity monitoring | Accepted |
| [014](./014-shared-websocket-transport-in-base-adapter.md) | Move the shared WebSocket transport handling into `BaseAdapter` and apply it to Discord | Accepted |
| [015](./015-agent-write-capability-routing.md) | Guard write-capable steps with an internal capability check that is never exposed to the router | Accepted |
| [016](./016-issue-agent-read-write-rename.md) | Rename IssueAgent/IssueUpdateAgent to IssueReadAgent/IssueWriteAgent | Accepted |
| [017](./017-inbound-chat-webhook-gateway.md) | Inbound chat webhook gateway (amends the scope of ADR-006) | Accepted |
| [018](./018-completion-llm-requests-timeout-no-retry.md) | Inline completion LLM requests use a short timeout and no retries | Accepted (partially superseded by ADR-074) |
| [019](./019-completion-request-suppression-tied-to-displayed-suggestion.md) | Completion request suppression lasts only while the suggestion is displayed | Accepted (mechanism in decision 2 refined by ADR-021) |
| [020](./020-plugin-logger-falls-back-to-rails-logger.md) | The plugin logger falls back to Rails.logger when it cannot be built | Accepted |
| [021](./021-snapshot-teardown-belongs-to-clear-suggestion.md) | Snapshot teardown belongs to clearSuggestion, and no-op editor events are ignored | Accepted |
| [022](./022-javascript-test-tooling-for-classic-scripts.md) | Vitest + jsdom for testing classic scripts via side-effect dynamic import | Accepted |
| [023](./023-javascript-coverage-ratchet-policy.md) | JavaScript coverage ratchet from measured baseline to 90%, distinct from Ruby's 95% | Accepted (Codecov clause amended by ADR-024) |
| [024](./024-javascript-coverage-sent-to-codecov-informational-only.md) | JavaScript coverage is uploaded to Codecov as an informational-only flag | Accepted |
| [025](./025-erb-js-bridge-value-passing-pattern.md) | ERB-JS bridge value passing pattern (data-* attributes + init call) | Accepted |
| [026](./026-shared-js-helper-extraction-threshold.md) | Shared JS helper extraction threshold (3+ occurrences or substantively identical) | Accepted |
| [027](./027-eslint-quality-rule-ratchet.md) | ESLint naming/explicitness/size/complexity rules start at a measured baseline and ratchet down | Accepted |
| [028](./028-eslint-plugin-jsdoc-enforcement.md) | eslint-plugin-jsdoc enforces the existing JSDoc convention | Accepted |
| [029](./029-search-issues-cross-project-scoping.md) | search_issues cross-project scoping | Accepted |
| [030](./030-list-project-activities-cross-project-scoping.md) | list_project_activities cross-project scoping | Accepted |
| [031](./031-mcp-endpoint-rejects-subscriptions-listen.md) | MCP endpoint rejects subscriptions/listen | Accepted |
| [032](./032-mcp14-restore-subscriptions-listen-rejection.md) | Restore subscriptions/listen rejection under mcp 1.4.0 | Accepted |
| [033](./033-list-project-activities-project-batch-load.md) | Batch-load projects for list_project_activities response | Accepted |
| [034](./034-search-issues-batch-hours.md) | Batch-load hours for search_issues response | Accepted |
| [035](./035-project-index-legend-body-bottom-hook.md) | Add the AI Helper legend entry via view_layouts_base_body_bottom + JS relocation | Accepted |
| [036](./036-all-projects-data-access-scope.md) | All-projects data-access scope decouples data access from the ai_helper module | Accepted (scope amended by ADR-037) |
| [037](./037-data-access-scope-applies-to-every-tool.md) | The data-access scope applies to every tool, and repository tools gain Redmine's own permission checks | Accepted |
| [038](./038-issue-summary-role-enrichment-gated-on-project-instructions.md) | Issue-summary role enrichment is gated on project instructions and resolved through memberships only | Accepted |
| [039](./039-log-file-location-resolved-from-runtime-logger.md) | The Redmine log file is resolved from the running Rails.logger | Accepted |
| [040](./040-tests-must-not-assume-time-advances.md) | Tests must not assume time advances under Redmine's frozen test clock | Accepted |
| [041](./041-editor-overlays-layered-by-dom-order-without-z-index.md) | Editor overlays are layered by DOM order, without z-index | Accepted |
| [042](./042-model-profile-temperature-is-optional.md) | Model profile temperature is optional; unset means the request omits it | Accepted |
| [043](./043-text-attachments-converted-using-redmine-encoding-setting.md) | Text attachments are converted to UTF-8 using Redmine's encoding setting; unconvertible content is replaced by a note | Accepted |
| [044](./044-health-reports-always-rendered-as-markdown.md) | Health reports are always rendered and edited as Markdown, independent of the text formatting setting | Accepted |
| [045](./045-health-report-edit-keeps-original-and-latest-only.md) | Health report edits keep only the original and the latest version, with optimistic locking | Accepted |
| [046](./046-streaming-renders-coalesced-per-animation-frame.md) | Streaming renders are coalesced to at most one per animation frame | Accepted |
| [047](./047-version-write-tools-reject-disallowed-attributes.md) | Version write tools reject disallowed sharing and non-editable custom fields | Proposed |
| [048](./048-version-write-tools-return-expected-failures-as-error-results.md) | Version tools return user-caused failures as error results and raise system failures | Proposed |
| [049](./049-migrate-to-ruby-llm-2-1-and-require-ruby-3-2.md) | Migrate to RubyLLM 2.1 and require Ruby 3.2 or later | Proposed (partially superseded by ADR-084) |
| [050](./050-replace-ruby-llm-mcp-with-built-in-mcp-client.md) | Replace ruby_llm-mcp with RubyLLM's built-in MCP client | Proposed |
| [051](./051-prompt-caching-with-split-system-prompt.md) | Prompt caching with a split system prompt | Proposed |
| [052](./052-web-search-via-dedicated-agent.md) | Web search through a dedicated agent, with sources carried on the agent instances | Proposed |
| [053](./053-processing-reaction-lifecycle.md) | Processing reaction lifecycle owned by the gateway | Proposed (superseded by ADR-054) |
| [054](./054-chat-channel-progress-message.md) | Progress message for chat channel questions | Proposed |
| [055](./055-slack-markdown-block-replies.md) | Slack replies as markdown blocks | Accepted |
| [056](./056-dashboard-health-report-frame-capped-by-viewport.md) | Cap the dashboard health report frame, not the pane, by viewport height | Accepted |
| [057](./057-ai-output-tables-styled-on-the-server.md) | Style AI output tables on the server, not by re-parsing in the browser | Accepted |
| [058](./058-health-report-charts-placeholder-rendering.md) | Draw health report charts from stored metrics via placeholder directives | Accepted |
| [059](./059-health-report-chart-form-by-information.md) | Choose each health report chart's form by what helps the reader | Accepted |
| [060](./060-health-report-visibility-follows-view-permission.md) | Health report visibility follows the view_ai_helper permission | Accepted |
| [061](./061-health-report-pdf-body-drawn-by-redmine-pdf-renderer.md) | Draw the health report PDF body with Redmine's PDF renderer from the screen HTML | Accepted |
| [062](./062-office-attachments-sent-as-redmine-markdown-preview.md) | Send Office attachments to the LLM as Redmine's Markdown preview | Accepted (partially superseded by ADR-074) |
| [063](./063-prompt-template-strict-input-variables.md) | PromptTemplate#format requires the declared variables exactly | Accepted |
| [064](./064-chat-popup-moves-the-sidebar-element.md) | Show the chat as a popup by moving the sidebar element | Accepted |
| [065](./065-chat-popup-close-animation-reverses-open.md) | Animate the chat popup closing as the reverse of opening | Accepted |
| [066](./066-devcontainer-uses-local-headless-chromium.md) | Run Playwright MCP against a local headless Chromium in the devcontainer | Accepted |
| [067](./067-project-management-tools-check-permissions-on-every-object.md) | Project management tools check permissions on every object they use | Proposed |
| [068](./068-project-management-tools-atomic-writes-and-guard-scope.md) | Project management tools write atomically and state the guard scope precisely | Proposed |
| [069](./069-project-management-tools-adr-067-claims-superseded.md) | State which ADR-067 claims ADR-068 supersedes, and type-check boolean tool arguments | Proposed |
| [070](./070-journal-edit-form-aids-attachment.md) | Attach typo check and auto-completion to comment edit forms through a hook and a MutationObserver | Accepted |
| [071](./071-comment-completion-context.md) | Comment completion context: note context everywhere, newest-first history, edit scope by earlier comments | Accepted (partially superseded by ADR-074) |
| [072](./072-redmine-6-fallbacks-for-open-color-variables.md) | Redmine 6 fallbacks for Open Color variables in plugin stylesheets | Accepted |
| [073](./073-issue-form-aids-reattach-on-rerender.md) | Re-attach the issue form aids on every re-render of #all_attributes | Accepted |
| [074](./074-ruby-llm-2-2-connection-error-classification.md) | Classify LLM network failures with RubyLLM::ConnectionError | Accepted |
| [075](./075-time-entry-tool-closed-projects.md) | Apply the AI Helper data access rule to closed projects in the time entry listing | Accepted |
| [076](./076-conversation-access-owner-scope.md) | Limit chat conversation access to the owner, with administrators exempt | Accepted |
| [077](./077-sub-issue-creation-authorization.md) | Check Redmine's issue creation permissions before drafting or creating sub-issues | Accepted |
| [078](./078-custom-command-authorization.md) | Authorize custom command creation, editing and deletion | Accepted |
| [079](./079-issue-write-tools-authorization.md) | Authorize issue creation and update by field, and hide issues the user cannot see | Accepted |
| [080](./080-user-tools-argument-allowlist-and-visibility.md) | Check every user tool argument, build SQL from constants, and return only visible users | Accepted |
| [081](./081-deny-ai-helper-permissions-to-anonymous-user.md) | Deny every AI Helper permission to the anonymous user | Accepted |
| [082](./082-activity-event-url-relative-path.md) | Return activity event_url as a path on the Redmine host | Accepted |
| [083](./083-send-profile-max-tokens-only-when-positive.md) | Send the model profile's max_tokens only when it is a positive integer | Accepted |
| [084](./084-let-openai-compatible-profiles-choose-api-protocol.md) | Let OpenAI-compatible profiles choose the API protocol | Accepted |
| [085](./085-ai-helper-data-follows-redmine-field-visibility.md) | AI Helper data follows Redmine's field-level visibility for the viewer | Accepted |
| [086](./086-langfuse-send-failures-do-not-fail-ai-requests.md) | Langfuse send failures do not fail AI requests | Accepted |
| [087](./087-e2e-redmine-isolation.md) | Isolate the Playwright E2E Redmine from the developer's Redmine | Accepted |
| [088](./088-browser-requests-use-server-generated-urls.md) | Browser requests use server-generated URLs | Accepted |
| [089](./089-plugin-registers-secret-log-filters.md) | The plugin registers the secret log filters itself | Accepted |
