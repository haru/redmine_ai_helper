# Specification Feedback Log

This directory records corrections the user requested on AI-written specifications, together with an analysis of why the AI produced the original text.

## Purpose

AI-generated specifications often miss the author's intent and need correction. Each correction is recorded here so that the same kind of mistake is not repeated. Before writing or updating a specification, read the index below and the entries relevant to the feature.

## When to record

Record an entry when the user asks to correct an AI-written specification artifact and the correction is applied:

- `specs/` feature artifacts (`spec.md`, `plan.md`, `tasks.md`, `research.md`, `data-model.md`, contracts, etc.)
- Design documents written for a feature

Do **not** record:

- Typo fixes or pure wording changes that do not change meaning
- Changes the user makes for reasons unrelated to the AI output (e.g. the user changed requirements that were captured correctly)

When one correction request contains several points, combine the points that share a root cause into one entry and split points with different root causes into separate entries.

## Rules

- **Append-only**: never modify or delete past entries. If an entry turns out to be wrong, add a new entry that references and corrects it. The only edits allowed on existing files are adding rows to this README's index and, when an entry's prevention rule is promoted, updating that entry's **Promoted to** field and the matching index cell.
- **English only**: all entries must be written in English, even when the conversation was in another language. Quote the user's feedback as a faithful English translation.
- **Numbered sequentially**: use the format `NNN-short-title.md` (e.g., `001-assumed-default-permission.md`). If another branch merged an entry with the same number first, renumber yours (file name, heading, and index row) before merging.
- Use the `record-spec-feedback` skill to create entries.

## Root-cause categories

| Category | Meaning |
|----------|---------|
| `missing-context` | Information needed to write it correctly was not available to the AI (not in the request, specs, wiki, or code) |
| `unconfirmed-assumption` | The AI filled an ambiguous point with a guess instead of asking |
| `intent-misread` | The request was clear, but the AI interpreted it differently |
| `scope-creep` | The AI added requirements, behavior, or work that was not requested |
| `scope-gap` | The AI omitted something that was requested or clearly implied |
| `convention-unknown` | The AI did not follow an existing specification, behavior, or project convention it could have found |
| `granularity` | The level of detail was wrong (too detailed, too abstract, implementation details in the spec, etc.) |
| `other` | None of the above; explain in the entry and consider adding a new category |

Add a new category to this table when a recurring cause does not fit the existing ones.

## Template

```markdown
# SF-NNN: Title

**Date**: YYYY-MM-DD
**Feature**: specs/NNN-feature-name (branch `feature/NNN-...`)
**Artifact**: spec.md | plan.md | tasks.md | <other file>
**Category**: <category from the table>
**Related**: SF-NNN, ... (entries with the same pattern; "None" if none)

## Feedback

What the user pointed out (faithful English summary or translated quote).

## What the AI Wrote

The relevant part of the original output (excerpt or summary).

## Correction

How the artifact was changed.

## Root Cause

Why the AI produced the original text: what it relied on, what it should have
checked or asked, and why it did not.

## Prevention

A concrete, checkable rule to apply when writing future specifications.

**Promoted to**: AGENTS.md | constitution | <skill> | Not yet
```

## Index

| Entry | Title | Category | Feature | Promoted to |
|-------|-------|----------|---------|-------------|
| [SF-001](./001-assumed-azure-protocol.md) | Assumed Azure OpenAI keeps Chat Completions without asking | unconfirmed-assumption | 069-ruby-llm-2-1-migration | Not yet |
| [SF-002](./002-added-langfuse-token-breakdown.md) | Added Langfuse token breakdown fields not recorded today | scope-creep | 069-ruby-llm-2-1-migration | Not yet |
| [SF-003](./003-missed-leader-system-prompt.md) | Limited prompt reordering to the common agent prompt and missed the leader prompt | scope-gap | 070-prompt-caching | AGENTS.md |
| [SF-004](./004-citation-order-not-revisited-after-agent-decision.md) | Kept a citation order tied to the final answer after choosing a dedicated search agent | other | 071-web-search-citations | Not yet |
| [SF-005](./005-settings-contract-assumed-model-profile-present.md) | Settings contract dereferenced the main model profile without checking it can be unset | convention-unknown | 071-web-search-citations | Not yet |
| [SF-006](./006-web-search-contract-error-handling-scope.md) | Web search contract accepted cut-off answers and rescued every error in the agent | convention-unknown | 071-web-search-citations | Not yet |
| [SF-007](./007-excluded-discord-from-shared-removal.md) | Excluded Discord from a feature to restore a reaction removed from both chat adapters | scope-gap | 072-restore-slack-processing-reaction | AGENTS.md |
| [SF-008](./008-lifecycle-written-without-reading-gateway-queue.md) | Reaction lifecycle requirements written without reading the gateway queue and shutdown code | convention-unknown | 072-restore-slack-processing-reaction | AGENTS.md |
| [SF-009](./009-discord-error-code-claimed-from-docs-without-checking.md) | Discord reaction error claimed to come from the official docs without checking them | unconfirmed-assumption | 072-restore-slack-processing-reaction | AGENTS.md |
| [SF-010](./010-contract-prescribed-rescue-of-all-standard-errors.md) | Contract prescribed rescuing every StandardError from the adapter calls | convention-unknown | 073-chat-channel-progress | AGENTS.md |
| [SF-011](./011-failure-notice-included-in-markdown-formatting.md) | Included the failure notice in Slack Markdown formatting without reading its dedicated send path | convention-unknown | 074-slack-markdown-rendering | Not yet |
| [SF-012](./012-delivery-failure-notice-text-not-revisited.md) | Kept the "error while generating" notice for a new answer-delivery failure | scope-gap | 074-slack-markdown-rendering | Not yet |
| [SF-013](./013-edit-form-state-assumed-unaffected.md) | Assumed the edit-form state was unaffected by the clipping bug without measuring it | unconfirmed-assumption | 075-fix-health-report-clipping | Not yet |
| [SF-014](./014-fr-required-layout-not-expressible-in-css.md) | Required an exact "shrink to the remaining height" layout without checking that CSS can express it | unconfirmed-assumption | 075-fix-health-report-clipping | Not yet |
| [SF-015](./015-shared-renderer-fix-limited-to-one-screen.md) | Limited a fix in a shared Markdown renderer to one screen and froze the other callers | scope-gap | 076-fix-health-report-table-style | AGENTS.md |
| [SF-016](./016-alignment-kept-as-before-without-measuring.md) | Required table alignment to stay "as before" without measuring it in each view | unconfirmed-assumption | 076-fix-health-report-table-style | Not yet |
| [SF-017](./017-redmine-table-stripes-described-without-reading-css.md) | Described Redmine's table stripes from memory and required equal row colours everywhere | unconfirmed-assumption | 076-fix-health-report-table-style | AGENTS.md |
| [SF-018](./018-disabled-link-required-without-checking-redmine-css.md) | Required a visibly disabled link without checking that Redmine has a style for it | unconfirmed-assumption | 077-fix-dashboard-health-report-error | AGENTS.md |
| [SF-019](./019-streaming-placeholder-visibility-assumed.md) | Allowed raw chart directives to show during streaming without asking | unconfirmed-assumption | 078-health-report-charts | Not yet |
| [SF-020](./020-chart-form-chosen-for-implementation-ease.md) | Chose one chart form for every chart type for implementation ease without asking | unconfirmed-assumption | 078-health-report-charts | AGENTS.md |
| [SF-021](./021-chart-form-heuristic-applied-mechanically.md) | Applied a chart-form heuristic to every type without checking what each chart tells the reader | intent-misread | 078-health-report-charts | Not yet |
| [SF-022](./022-semantic-color-ignored-for-ordered-stages.md) | Assigned palette colors by position to stages that carry a meaning | unconfirmed-assumption | 078-health-report-charts | Not yet |
| [SF-023](./023-research-kept-doughnut-api-after-adr.md) | Research R-009 kept the doughnut drawing API after ADR-059 dropped donut charts | scope-gap | 078-health-report-charts | Not yet |
| [SF-024](./024-export-presentation-asked-per-element.md) | Asked about PDF presentation element by element instead of requiring the export to match the screen | intent-misread | 079-fix-health-report-pdf-table | Not yet |
| [SF-025](./025-pdf-styling-reinvented-instead-of-reusing-redmine-renderer.md) | Planned PDF styling tweaks and asked about them instead of reusing Redmine's own PDF renderer as-is | intent-misread | 079-fix-health-report-pdf-table | Not yet |
| [SF-026](./026-screen-match-read-as-style-match.md) | Read "match the screen" as matching styles and wrote a style-level user story | intent-misread | 079-fix-health-report-pdf-table | Not yet |
| [SF-027](./027-issue-decision-point-settled-without-asking.md) | Settled an issue's open decision point on embedded images without asking | unconfirmed-assumption | 080-office-attachment-markdown | Not yet |
| [SF-028](./028-empty-conversion-not-checked-against-notice-policy.md) | Kept sending an empty conversion result silently after choosing to report missing content | unconfirmed-assumption | 080-office-attachment-markdown | Not yet |
| [SF-029](./029-caller-audit-skipped-exception-handling.md) | Caller audit for a new exception checked return-value use but not the callers' rescues | scope-gap | 080-office-attachment-markdown | AGENTS.md |
| [SF-030](./030-research-dropped-fr-condition.md) | Research decision dropped the condition that the FR put on the UTF-8 repair | scope-gap | 080-office-attachment-markdown | Not yet |
| [SF-031](./031-file-path-put-in-exception-message.md) | Put the template file path in an exception message without checking where the message goes | convention-unknown | 081-fix-prompt-template-validation | Not yet |
| [SF-032](./032-popup-default-placement-ignored-sidebar-origin.md) | Offered popup default placements unrelated to the sidebar the form comes from | unconfirmed-assumption | 083-chat-form-popup | Not yet |
| [SF-033](./033-popup-assumed-available-in-flyout-layout.md) | Assumed the popup stays available in the narrow flyout layout without asking | unconfirmed-assumption | 083-chat-form-popup | Not yet |
| [SF-034](./034-popup-buttons-given-tooltip-unlike-redmine-ui-buttons.md) | Gave the popup buttons a tooltip although Redmine's UI-operation buttons have none | convention-unknown | 083-chat-form-popup | Not yet |
| [SF-035](./035-popup-open-icon-chosen-without-asking.md) | Chose a generic icon for "open in popup" without asking | unconfirmed-assumption | 083-chat-form-popup | Not yet |
| [SF-036](./036-confirmation-policy-reused-without-checking-reversibility.md) | Reused the "confirm only deletions" policy without checking that new operations are reversible | unconfirmed-assumption | 084-project-management-tools | Not yet |
| [SF-037](./037-success-criterion-promised-unenforceable-consent-guarantee.md) | Success criterion promised a consent guarantee that the tools cannot enforce | unconfirmed-assumption | 084-project-management-tools | Not yet |
| [SF-038](./038-object-level-permission-checks-not-specified.md) | Specified only action permissions and left the permissions on the objects an operation uses unstated | scope-gap | 084-project-management-tools | Not yet |
| [SF-039](./039-permission-bypass-added-to-chosen-option.md) | Added "regardless of the creator's permission" to the user's choice to always enable the AI Helper module | scope-creep | 084-project-management-tools | AGENTS.md |
| [SF-040](./040-tool-name-chosen-at-length-limit.md) | Chose a tool name exactly at the 64-character limit with no test guarding it | unconfirmed-assumption | 084-project-management-tools | Not yet |
| [SF-041](./041-new-tool-added-instead-of-asking-to-extend-existing.md) | Added a near-duplicate tool instead of asking whether to extend the existing one | unconfirmed-assumption | 084-project-management-tools | Not yet |
| [SF-042](./042-edit-context-copied-from-new-comment-without-reading-prompt.md) | Gave an edited comment the new-comment completion context without reading what the prompt does with it | unconfirmed-assumption | 085-journal-edit-typo-completion | Not yet |
| [SF-043](./043-existing-completion-context-assumed-from-server-code.md) | Described the new-comment completion context from the server code without checking what the browser sends | unconfirmed-assumption | 085-journal-edit-typo-completion | Not yet |
| [SF-044](./044-test-plan-prescribed-setup-through-code-under-test.md) | Test plan prescribed test-store internals and built the precondition through the code under test | granularity | 086-fix-session-conversation-id | Not yet |
| [SF-045](./045-popup-colors-offered-by-version-not-sidebar.md) | Offered popup colors per Redmine version instead of the sidebar the popup comes from | convention-unknown | 087-fix-popup-oc-colors | Not yet |
| [SF-046](./046-open-color-proposed-for-redmine-6-without-searching-counterpart.md) | Proposed Open Color values for Redmine 6 without searching Redmine 6 for the counterpart | convention-unknown | 087-fix-popup-oc-colors | Not yet |
| [SF-047](./047-project-switch-condition-assumed-from-spec-not-erb.md) | Required display conditions to follow the switched-to project without reading the partial that decides them | convention-unknown | 088-fix-issue-form-rerender | Not yet |
| [SF-048](./048-admin-excluded-from-access-unlike-redmine.md) | Kept admins under the conversation owner restriction, unlike Redmine's admin access | convention-unknown | 090-fix-conversation-owner-check | Not yet |
| [SF-049](./049-plan-fixed-file-layout-without-checking-class-length.md) | Plan put new methods in a controller that was at its RuboCop size limit | convention-unknown | 091-fix-sub-issue-permission | Not yet |
| [SF-050](./050-spec-edge-case-contradicted-contract-for-project-less-post.md) | Spec edge case contradicted the contract for a project command sent without a project | other | 092-fix-custom-command-permission | Not yet |
| [SF-051](./051-spec-omitted-rejected-input-boundaries.md) | Spec omitted undeclared keys, upper bounds and blank input, and froze wrong tool descriptions | scope-gap | 094-fix-list-users-sql | Not yet |
| [SF-052](./052-permission-override-contract-ignored-nil-action.md) | Permission override contract raised on the nil action Redmine passes | unconfirmed-assumption | 095-fix-anonymous-access | Not yet |
| [SF-053](./053-let-routing-error-through-without-reading-its-message.md) | Let the routing error through without reading what its message contains | unconfirmed-assumption | 097-fix-activity-event-url | Not yet |
| [SF-054](./054-event-url-reason-and-path-wording-contradicted-research.md) | Gave a reason that also applied to the chosen call, and a path wording that contradicted the measurement | unconfirmed-assumption | 097-fix-activity-event-url | Not yet |
| [SF-055](./055-connection-test-left-unvalidated-after-save-validation.md) | Left the connection test unvalidated after adding save-time validation, without asking | unconfirmed-assumption | 099-send-configured-max-tokens | Not yet |
| [SF-056](./056-wire-field-name-stated-without-checking-protocol-selection.md) | Stated the request field name for OpenAI-compatible without checking which protocol it uses | unconfirmed-assumption | 099-send-configured-max-tokens | Not yet |
| [SF-057](./057-whitespace-input-not-considered-for-numeric-validation.md) | Added numeric validation without considering surrounding whitespace in the input | scope-gap | 099-send-configured-max-tokens | Not yet |
| [SF-058](./058-same-as-before-criterion-conflicted-with-new-rule.md) | Required "same as before" while the new rule changed the endpoint for some model names | unconfirmed-assumption | 101-openai-compatible-api-protocol | Not yet |
| [SF-059](./059-version-page-time-permission-stated-without-reading-view.md) | Stated the version page's spent-time permission without reading the view | unconfirmed-assumption | 102-fix-issue-data-visibility | AGENTS.md |
| [SF-060](./060-version-estimated-hours-set-out-of-scope-without-checking-aggregate.md) | Put the version's estimated hours out of scope without checking which issues the sum includes | unconfirmed-assumption | 102-fix-issue-data-visibility | Not yet |
| [SF-061](./061-health-report-prompts-not-considered-for-omitted-data.md) | Did not specify how the report prompts treat metrics that are now omitted | scope-gap | 102-fix-issue-data-visibility | Not yet |
| [SF-062](./062-send-failure-exceptions-listed-without-measuring.md) | Listed the send-failure exceptions without measuring what Net::HTTP and URI raise | unconfirmed-assumption | 103-fix-langfuse-flush-failure | Not yet |
| [SF-063](./063-response-parsing-errors-missing-from-send-failures.md) | Left the response-parsing errors of Net::HTTP out of the send-failure list | unconfirmed-assumption | 103-fix-langfuse-flush-failure | AGENTS.md |
| [SF-064](./064-think-model-option-proposed-without-reading-callers.md) | Proposed verifying the think model through chat without reading which features always use it | unconfirmed-assumption | 105-playwright-e2e-tests | Not yet |
| [SF-065](./065-langfuse-mcp-isolation-added-to-e2e-spec.md) | Added Langfuse and MCP isolation to the E2E spec from a general "do not affect the dev environment" constraint | scope-creep | 105-playwright-e2e-tests | Not yet |
| [SF-066](./066-base-call-asserted-for-think-only-feature.md) | Contract asserted a Base-model call for a feature that only calls the Think model | unconfirmed-assumption | 105-playwright-e2e-tests | Not yet |
| [SF-067](./067-task-reference-and-playwright-paths-not-checked.md) | Wrong task cross-reference and Playwright paths written without checking how they resolve | unconfirmed-assumption | 105-playwright-e2e-tests | Not yet |
| [SF-068](./068-e2e-harness-edge-conditions-unspecified.md) | E2E harness left timeout, equal model names and support tests unspecified | scope-gap | 105-playwright-e2e-tests | Not yet |
| [SF-069](./069-e2e-spec-assumed-behaviour-never-observed.md) | E2E spec assumed plugin and Playwright behaviour that implementation showed to be different | unconfirmed-assumption | 105-playwright-e2e-tests | Not yet |
| [SF-070](./070-same-cause-audit-phrased-by-symptom.md) | Audit requirement phrased by the symptom missed a site with the same cause | scope-gap | 104-fix-subdirectory-urls | AGENTS.md |
| [SF-071](./071-same-cause-grep-not-extended-to-prompt-templates.md) | Same-cause grep for the link instruction stopped at the shared prompts | scope-gap | 104-fix-subdirectory-urls | Not yet |
| [SF-072](./072-error-rule-applied-to-two-of-three-scripts.md) | "Throw when the URL is missing" decided for two scripts, left out for the third | scope-gap | 104-fix-subdirectory-urls | Not yet |
| [SF-073](./073-secret-leak-audit-stopped-at-request-log.md) | Secret-leak audit stopped at the request log and put the SQL log filter out of scope | scope-gap | 107-filter-secret-params-log | Not yet |
