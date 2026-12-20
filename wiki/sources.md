# Source Registry

Append-only IDs (S001, S002…). Dedup key: normalized path or URL.
Sources are immutable inputs — the wiki never edits them.

| ID | Source | Type | First ingested | Last ingested | Pages touched |
|----|--------|------|----------------|---------------|---------------|
| S001 | specs/034-chat-history-context (research.md + plan.md) | feature-artifact | 2026-08-01 | 2026-08-01 | chat-channel-gateway-architecture.md, chat-context-import.md, discord-message-content-intent.md, chat-history-apis.md |
| S002 | README.md | file | 2026-08-01 | 2026-08-01 | plugin-overview.md, chat-channel-gateway-architecture.md, mcp-integration.md, vector-search.md, nginx-sse-proxy.md, multi-modal-file-support.md, custom-commands.md, health-report.md |
| S003 | specs/006-think-model/spec.md | feature-artifact | 2026-08-01 | 2026-08-01 | think-model.md, base-agent-llm-calls.md, plugin-overview.md, health-report.md |
| S004 | specs/007-vector-model-profile/spec.md | feature-artifact | 2026-08-01 | 2026-08-01 | vector-search.md |
| S005 | https://deepwiki.com/haru/redmine_ai_helper/2-core-architecture | url | 2026-08-01 | 2026-08-01 | multi-agent-architecture.md, base-agent-llm-calls.md, plugin-overview.md |
| S006 | https://deepwiki.com/haru/redmine_ai_helper/6-mcp-(model-context-protocol)-integration | url | 2026-08-01 | 2026-08-01 | mcp-integration.md |
| S007 | specs/012-mcp-server-endpoint/spec.md | feature-artifact | 2026-08-01 | 2026-08-01 | mcp-integration.md |
| S008 | https://deepwiki.com/haru/redmine_ai_helper/2.2-tool-system-and-tool-providers | url | 2026-08-01 | 2026-08-01 | tool-system.md, multi-agent-architecture.md, vector-search.md |
| S009 | https://deepwiki.com/haru/redmine_ai_helper/2.3-llm-provider-layer | url | 2026-08-01 | 2026-08-01 | llm-provider-layer.md, base-agent-llm-calls.md, multi-agent-architecture.md |
| S010 | https://deepwiki.com/haru/redmine_ai_helper/5-vector-search-subsystem | url | 2026-08-01 | 2026-08-01 | vector-search-internals.md, vector-search.md |
| S011 | https://deepwiki.com/haru/redmine_ai_helper/3.3-project-health-reports | url | 2026-08-01 | 2026-08-01 | health-report.md |
| S012 | specs/022-vector-project-selection/spec.md | feature-artifact | 2026-08-01 | 2026-08-01 | vector-search-internals.md, vector-search.md |
| S013 | https://deepwiki.com/haru/redmine_ai_helper/3.1-ai-chat-sidebar | url | 2026-08-01 | 2026-08-01 | chat-sidebar.md, plugin-overview.md |
| S014 | https://deepwiki.com/haru/redmine_ai_helper/3.2-issue-ai-features | url | 2026-08-01 | 2026-08-01 | issue-ai-features.md, plugin-overview.md |
| S015 | docs/adr/009-discord-message-content-intent-required.md | file | 2026-08-01 | 2026-08-01 | discord-message-content-intent.md |
| S016 | specs/043-issue-create-routing (research.md + plan.md) | feature-artifact | 2026-08-07 | 2026-08-07 | agent-write-capability-routing.md, multi-agent-architecture.md, tool-system.md, mcp-integration.md |
| S017 | docs/adr/016-issue-agent-read-write-rename.md | file | 2026-08-07 | 2026-08-07 | agent-write-capability-routing.md, issue-ai-features.md, multi-agent-architecture.md |
| S018 | specs/044-inbound-chat-webhook (research.md + plan.md) | feature-artifact | 2026-08-08 | 2026-08-08 | inbound-chat-webhook-ingest.md, inbound-webhook-endpoint.md, inbound-event-queue.md, chat-channel-gateway-architecture.md, mcp-integration.md |
| S019 | docs/adr/017-inbound-chat-webhook-gateway.md | file | 2026-08-08 | 2026-08-08 | public-url-scope.md, chat-channel-gateway-architecture.md, inbound-chat-webhook-ingest.md, inbound-webhook-endpoint.md |
| S020 | docs/inbound_chat_adapter_development.md | file | 2026-08-08 | 2026-08-08 | inbound-adapter-development.md, inbound-webhook-endpoint.md, inbound-event-queue.md |
| S021 | specs/045-fix-autocompletion-request-pileup (research.md + plan.md) | feature-artifact | 2026-08-20 | 2026-08-20 | completion-request-timeout-policy.md, completion-suppression-scope.md, inline-completion-request-flow.md, js-test-convention.md, issue-ai-features.md, llm-provider-layer.md, base-agent-llm-calls.md |
| S022 | docs/adr/020-plugin-logger-falls-back-to-rails-logger.md | file | 2026-08-21 | 2026-08-21 | inline-completion-request-flow.md |
| S023 | docs/adr/021-snapshot-teardown-belongs-to-clear-suggestion.md | file | 2026-08-21 | 2026-08-21 | completion-suppression-scope.md, inline-completion-request-flow.md, completion-request-timeout-policy.md, js-test-convention.md |
| S024 | specs/046-js-quality-tooling (research.md + plan.md) | feature-artifact | 2026-08-22 | 2026-08-22 | js-quality-tooling.md, classic-script-testing-strategy.md, js-coverage-ratchet-policy.md, js-test-convention.md |
| S025 | docs/adr/024-javascript-coverage-sent-to-codecov-informational-only.md | file | 2026-08-22 | 2026-08-22 | js-coverage-ratchet-policy.md |
| S026 | specs/049-search-issues-optional-project (research.md + plan.md) | feature-artifact | 2026-08-24 | 2026-08-24 | search-issues-cross-project-scoping.md, tool-system.md |
| S027 | specs/051-mcp-reject-subscriptions-listen (research.md + spec.md + plan.md) | feature-artifact | 2026-08-26 | 2026-08-26 | mcp-integration.md, mcp-server-endpoint.md, mcp-listen-rejection.md |
| S028 | docs/adr/031-mcp-endpoint-rejects-subscriptions-listen.md | file | 2026-08-26 | 2026-08-26 | mcp-integration.md, mcp-server-endpoint.md, mcp-listen-rejection.md |
| S029 | specs/051-mcp-reject-subscriptions-listen/review-summary.md | feature-artifact | 2026-08-26 | 2026-08-26 | mcp-listen-rejection.md |
| S030 | specs/052-fix-mcp14-subscriptions-listen (research.md + plan.md) | feature-artifact | 2026-08-28 | 2026-08-28 | mcp-listen-rejection.md, mcp-listen-rejection-1-4-0-fix.md, mcp-server-endpoint.md |
| S031 | docs/adr/032-mcp14-restore-subscriptions-listen-rejection.md | file | 2026-08-28 | 2026-08-28 | mcp-listen-rejection.md, mcp-listen-rejection-1-4-0-fix.md, mcp-server-endpoint.md |
| S032 | specs/056-wiki-parent-id (research.md + plan.md) | feature-artifact | 2026-09-01 | 2026-09-01 | wiki-tools.md, tool-system.md |
| S033 | specs/057-all-projects-scope (research.md + plan.md) | feature-artifact | 2026-09-07 | 2026-09-07 | all-projects-data-access-scope.md, all-projects-scope-effects.md, tool-system.md, search-issues-cross-project-scoping.md, vector-search-internals.md, vector-search.md, mcp-integration.md, plugin-overview.md |
| S034 | docs/adr/037-data-access-scope-applies-to-every-tool.md | file | 2026-09-12 | 2026-09-12 | all-projects-data-access-scope.md, all-projects-scope-effects.md, tool-system.md, mcp-integration.md |
| S035 | specs/058-issue-summary-instructions (research.md + plan.md) | feature-artifact | 2026-09-20 | 2026-09-20 | issue-summary-instructions-role-gating.md, issue-summary-instructions-prompt-template.md, issue-ai-features.md |
| S036 | specs/060-log-file-viewer (research.md + plan.md) | feature-artifact | 2026-09-23 | 2026-09-23 | log-file-location-resolution.md, log-file-reader.md, log-file-access-tools.md, tool-system.md, plugin-overview.md, mcp-server-endpoint.md, inline-completion-request-flow.md |
| S037 | specs/062-optional-temperature (research.md + plan.md) | feature-artifact | 2026-09-30 | 2026-09-30 | model-profile-optional-temperature.md, llm-provider-layer.md |
| S038 | specs/064-health-report-edit (research.md + plan.md) | feature-artifact | 2026-10-03 | 2026-10-03 | health-report.md, health-report-editing.md, health-report-markdown-rendering.md |
| S039 | specs/066-embedding-connection-test (research.md + plan.md) | feature-artifact | 2026-10-08 | 2026-10-08 | embedding-connection-test.md, vector-search.md, llm-provider-layer.md |
| S040 | specs/067-remove-unused-embedding-settings (research.md + plan.md) | feature-artifact | 2026-10-08 | 2026-10-08 | embedding-connection-test.md |
| S041 | specs/068-version-create-update (research.md + plan.md) | feature-artifact | 2026-10-08 | 2026-10-08 | version-write-tools.md, version-write-tools-error-policy.md, tool-system.md |
| S042 | specs/069-ruby-llm-2-1-migration (research.md + plan.md) | feature-artifact | 2026-10-11 | 2026-10-11 | ruby-llm-2-1-migration.md, mcp-integration.md, llm-provider-layer.md, base-agent-llm-calls.md, plugin-overview.md, tool-system.md |
| S043 | specs/070-prompt-caching (research.md + plan.md) | feature-artifact | 2026-10-11 | 2026-10-11 | prompt-caching.md, llm-provider-layer.md, base-agent-llm-calls.md, plugin-overview.md |
| S044 | specs/071-web-search-citations (research.md + plan.md) | feature-artifact | 2026-10-12 | 2026-10-12 | web-search-citations.md, multi-agent-architecture.md, llm-provider-layer.md, chat-sidebar.md, chat-channel-gateway-architecture.md, plugin-overview.md |
| S045 | specs/072-restore-slack-processing-reaction (research.md + plan.md) | feature-artifact | 2026-10-13 | 2026-10-13 | chat-processing-reaction.md, chat-channel-gateway-architecture.md |
| S046 | specs/073-chat-channel-progress (research.md + plan.md + contracts) | feature-artifact | 2026-10-13 | 2026-10-13 | chat-progress-message.md, chat-channel-gateway-architecture.md |
| S047 | specs/074-slack-markdown-rendering (research.md + plan.md) + docs/adr/055-slack-markdown-block-replies.md | feature-artifact | 2026-10-13 | 2026-10-13 | slack-markdown-block-replies.md, chat-channel-gateway-architecture.md, chat-progress-message.md |
| S048 | specs/075-fix-health-report-clipping (research.md + plan.md) + docs/adr/056-dashboard-health-report-frame-capped-by-viewport.md | feature-artifact | 2026-10-15 | 2026-10-15 | health-report-detail-pane-layout.md, health-report.md |
| S049 | specs/076-fix-health-report-table-style (research.md + plan.md) + docs/adr/057-ai-output-tables-styled-on-the-server.md | feature-artifact | 2026-10-16 | 2026-10-16 | health-report-markdown-rendering.md, health-report.md, chat-sidebar.md |
| S050 | specs/077-fix-dashboard-health-report-error (research.md + plan.md) | feature-artifact | 2026-10-17 | 2026-10-17 | health-report-generation-completion.md, health-report.md, health-report-detail-pane-layout.md |
| S051 | specs/078-health-report-charts (research.md + plan.md) + docs/adr/058-health-report-charts-placeholder-rendering.md | feature-artifact | 2026-10-17 | 2026-10-17 | health-report-charts.md, health-report.md |
| S052 | docs/code-review-feedback/047-*.md to 052-*.md (review of feature 078) | file | 2026-10-17 | 2026-10-17 | health-report-charts.md, health-report.md |
| S053 | docs/adr/059-health-report-chart-form-by-information.md + docs/spec-feedback/021-chart-form-heuristic-applied-mechanically.md | file | 2026-10-17 | 2026-10-17 | health-report-charts.md |
| S054 | docs/adr/060-health-report-visibility-follows-view-permission.md + docs/code-review-feedback/059-*.md to 062-*.md (Copilot review of PR #528) | file | 2026-10-18 | 2026-10-18 | health-report-charts.md, health-report.md |
| S055 | specs/079-fix-health-report-pdf-table (research.md + plan.md) + docs/adr/061-health-report-pdf-body-drawn-by-redmine-pdf-renderer.md | feature-artifact | 2026-10-18 | 2026-10-18 | health-report.md |
| S056 | specs/080-office-attachment-markdown (research.md + plan.md) + docs/adr/062-office-attachments-sent-as-redmine-markdown-preview.md | feature-artifact | 2026-10-21 | 2026-10-21 | multi-modal-file-support.md, office-attachments-markdown-preview.md |
| S057 | specs/081-fix-prompt-template-validation (research.md + plan.md) + docs/adr/063-prompt-template-strict-input-variables.md | feature-artifact | 2026-10-21 | 2026-10-21 | issue-summary-instructions-prompt-template.md |
| S058 | specs/083-chat-form-popup (research.md + plan.md) + docs/adr/064-chat-popup-moves-the-sidebar-element.md | feature-artifact | 2026-11-01 | 2026-11-01 | chat-sidebar.md, chat-popup.md, chat-popup-design-decisions.md |
| S059 | specs/083-chat-form-popup (research.md R-012 + spec.md FR-019) + docs/adr/065-chat-popup-close-animation-reverses-open.md | feature-artifact | 2026-11-01 | 2026-11-01 | chat-popup.md, chat-popup-design-decisions.md |
| S060 | specs/084-project-management-tools (research.md + plan.md) + docs/adr/067-project-management-tools-check-permissions-on-every-object.md + docs/adr/068-project-management-tools-atomic-writes-and-guard-scope.md | feature-artifact | 2026-11-03 | 2026-11-03 | project-management-tools.md |
| S061 | specs/085-journal-edit-typo-completion (research.md + plan.md) + docs/adr/070-journal-edit-form-aids-attachment.md + docs/adr/071-comment-completion-context.md | feature-artifact | 2026-11-03 | 2026-11-03 | comment-edit-form-aids.md, issue-ai-features.md, inline-completion-request-flow.md |
| S062 | specs/086-fix-session-conversation-id (research.md + plan.md) | feature-artifact | 2026-11-17 | 2026-11-17 | session-conversation-id-persistence.md, chat-sidebar.md |
| S063 | specs/087-fix-popup-oc-colors (research.md + plan.md) + docs/adr/072-redmine-6-fallbacks-for-open-color-variables.md | feature-artifact | 2026-11-21 | 2026-11-21 | redmine-6-open-color-fallbacks.md, chat-popup-design-decisions.md, chat-popup.md |
| S064 | specs/088-fix-issue-form-rerender (research.md + plan.md + spec.md) + docs/adr/073-issue-form-aids-reattach-on-rerender.md | feature-artifact | 2026-11-21 | 2026-11-21 | issue-ai-features.md, issue-form-rerender-resilience.md |
| S065 | specs/089-ruby-llm-2-2-upgrade (research.md + plan.md + spec.md) + docs/adr/074-ruby-llm-2-2-connection-error-classification.md | feature-artifact | 2026-11-21 | 2026-11-21 | completion-request-timeout-policy.md, embedding-connection-test.md, comment-edit-form-aids.md, office-attachments-markdown-preview.md, mcp-integration.md, mcp-tool-call-failures.md |
| S066 | specs/090-time-entries-tool (research.md + plan.md) + docs/adr/075-time-entry-tool-closed-projects.md | feature-artifact | 2026-12-01 | 2026-12-01 | time-entry-listing.md, tool-system.md |
| S067 | specs/090-fix-conversation-owner-check (research.md + plan.md) + docs/adr/076-conversation-access-owner-scope.md | feature-artifact | 2026-12-08 | 2026-12-08 | chat-sidebar.md, conversation-access-scope.md |
| S068 | specs/091-fix-sub-issue-permission (research.md + plan.md) + docs/adr/077-sub-issue-creation-authorization.md | feature-artifact | 2026-12-08 | 2026-12-09 | issue-ai-features.md, sub-issue-creation-authorization.md, tool-system-security.md |
| S069 | specs/092-fix-custom-command-permission (spec.md + research.md) + docs/adr/078-custom-command-authorization.md | feature-artifact | 2026-12-09 | 2026-12-09 | custom-commands.md |
| S070 | specs/093-fix-issue-update-visibility (spec.md + research.md) + docs/adr/079-issue-write-tools-authorization.md | feature-artifact | 2026-12-09 | 2026-12-09 | issue-write-tools-authorization.md, sub-issue-creation-authorization.md, tool-system-security.md |
| S071 | specs/094-fix-list-users-sql (spec.md + research.md) + docs/adr/080-user-tools-argument-allowlist-and-visibility.md | feature-artifact | 2026-12-09 | 2026-12-09 | tool-system-security.md |
| S072 | specs/095-fix-anonymous-access (spec.md + research.md) + docs/adr/081-deny-ai-helper-permissions-to-anonymous-user.md | feature-artifact | 2026-12-09 | 2026-12-09 | conversation-access-scope.md, anonymous-user-access.md |
| S073 | specs/097-fix-activity-event-url (spec.md + research.md) + docs/adr/082-activity-event-url-relative-path.md | feature-artifact | 2026-12-10 | 2026-12-10 | time-entry-listing.md, activity-event-url-path.md, tool-system.md |
| S074 | https://github.com/haru/redmine_ai_helper/pull/595 | url | 2026-12-10 | 2026-12-10 | row-order-dependent-tests.md, plugin-overview.md |
| S075 | https://github.com/haru/redmine_ai_helper/issues/597 | url | 2026-12-10 | 2026-12-10 | row-order-dependent-tests.md, issue-ai-features.md |
| S076 | specs/099-send-configured-max-tokens (spec.md + research.md) + docs/adr/083-send-profile-max-tokens-only-when-positive.md | feature-artifact | 2026-12-11 | 2026-12-11 | llm-provider-layer.md, model-profile-max-tokens.md, model-profile-optional-temperature.md |
| S077 | specs/100-fix-vector-journal-order (research.md + plan.md + tasks.md + spec.md) | feature-artifact | 2026-12-11 | 2026-12-11 | row-order-dependent-tests.md, issue-ai-features.md |
| S078 | specs/101-openai-compatible-api-protocol (spec.md + research.md) + docs/adr/084-let-openai-compatible-profiles-choose-api-protocol.md | feature-artifact | 2026-12-12 | 2026-12-12 | llm-provider-base-and-quirks.md, prompt-caching.md, ruby-llm-2-1-migration.md, model-profile-max-tokens.md |
| S079 | specs/102-fix-issue-data-visibility (spec.md + research.md + plan.md) + docs/adr/085-ai-helper-data-follows-redmine-field-visibility.md | feature-artifact | 2026-12-12 | 2026-12-12 | issue-data-field-visibility.md, issue-ai-features.md, health-report.md |
| S080 | specs/103-fix-langfuse-flush-failure/research.md + docs/adr/086-langfuse-send-failures-do-not-fail-ai-requests.md + docs/code-review-feedback/161-tests-raced-the-gems-periodic-flush-thread.md | feature-artifact | 2026-12-14 | 2026-12-14 | base-agent-llm-calls.md, multi-agent-architecture.md, langfuse-send-failures.md, chat-channel-gateway-operations.md |
| S081 | specs/105-playwright-e2e-tests (research.md + plan.md) + docs/adr/087-e2e-redmine-isolation.md | feature-artifact | 2026-12-16 | 2026-12-16 | e2e-redmine-isolation.md, e2e-test-execution-model.md, js-test-convention.md, plugin-overview.md |
| S082 | specs/104-fix-subdirectory-urls (research.md + plan.md + research-fr009-results.md) + docs/adr/088-browser-requests-use-server-generated-urls.md | feature-artifact | 2026-12-16 | 2026-12-16 | browser-requests-server-generated-urls.md, subdirectory-llm-link-root-path.md, health-report.md, issue-ai-features.md, inline-completion-request-flow.md, prompt-caching.md, plugin-overview.md |
| S083 | specs/107-filter-secret-params-log (research.md + plan.md) + docs/adr/089-plugin-registers-secret-log-filters.md | feature-artifact | 2026-12-20 | 2026-12-20 | secret-log-filter-registration.md, e2e-redmine-isolation.md |
