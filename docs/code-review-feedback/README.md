# Code Review Feedback Log

This directory records code review findings on AI-generated code that led to a code change, together with an analysis of why the AI produced the original code.

## Purpose

AI-generated code often receives review findings that require fixes. Each adopted finding is recorded here so that the same kind of mistake is not repeated. Before generating code, read the index below and the entries relevant to the files or area you are about to change.

## When to record

Record an entry when a finding from one of the following reviews leads to a code change:

- GitHub Copilot review on a pull request
- A local AI review (e.g. `/code-review`, `speckit-review-*` skills)

Do **not** record:

- Findings that were not adopted (no code change)
- Typo fixes or pure formatting changes

When one review contains several findings, combine the findings that share a root cause into one entry and split findings with different root causes into separate entries.

## Rules

- **Append-only**: never modify or delete past entries. If an entry turns out to be wrong, add a new entry that references and corrects it. The only edits allowed on existing files are adding rows to this README's index and, when an entry's prevention rule is promoted, updating that entry's **Promoted to** field and the matching index cell.
- **English only**: all entries must be written in English.
- **Numbered sequentially**: use the format `NNN-short-title.md` (e.g., `001-n-plus-one-in-version-list.md`). If another branch merged an entry with the same number first, renumber yours (file name, heading, and index row) before merging.
- Use the `record-code-review-feedback` skill to create entries.

## Root-cause categories

| Category | Meaning |
|----------|---------|
| `convention-violation` | The code broke a rule in AGENTS.md, the constitution, an ADR, or an established project pattern |
| `error-handling` | Wrong error handling (silent fallback, wrong error type, missing handling) |
| `security` | Security issue (XSS, injection, secret exposure, etc.) |
| `permission` | Missing or wrong Redmine permission / visibility check |
| `edge-case` | An input or state the code did not handle (nil, empty, boundary) |
| `performance` | Inefficient code (N+1 queries, unnecessary loading) |
| `test-gap` | Missing, weak, or environment-dependent tests |
| `readability` | Naming, duplication, unnecessary complexity |
| `doc-comment` | Inaccurate or missing comments / YARD docs |
| `other` | None of the above; explain in the entry and consider adding a new category |

Add a new category to this table when a recurring cause does not fit the existing ones.

## Template

```markdown
# CRF-NNN: Title

**Date**: YYYY-MM-DD
**Source**: GitHub Copilot (PR #NNN) | Local AI review (<skill or command>)
**Feature**: branch `feature/NNN-...` / PR #NNN
**Files**: path/to/file.rb, ...
**Category**: <category from the table>
**Related**: CRF-NNN, ... (entries with the same pattern; "None" if none)

## Feedback

What the reviewer pointed out (summary, with a link to the review comment if available).

## Original Code

The relevant excerpt of the code before the fix.

## Fix

How the code was changed (excerpt or summary, commit hash if available).

## Root Cause

Why the AI generated the original code: what it relied on, what it should have
checked, and why it did not.

## Prevention

A concrete, checkable rule to apply when generating future code.

**Promoted to**: AGENTS.md | constitution | ADR-NNN | <skill> | Not yet
```

## Index

| Entry | Title | Category | Source | Promoted to |
|-------|-------|----------|--------|-------------|
| [CRF-001](./001-azure-embed-provider-slug.md) | Azure embedding still used the :openai provider after the :azure migration | edge-case | Local AI review | Not yet |
| [CRF-002](./002-secrets-in-rejected-config-log.md) | Rejected MCP server config was logged in full, including credentials | security | Local AI review | Not yet |
| [CRF-003](./003-swallowed-mcp-and-structured-output-errors.md) | Errors swallowed or cached as empty results around MCP tools and structured output | error-handling | Local AI review | AGENTS.md |
| [CRF-004](./004-end-user-dropped-by-responses-protocol.md) | Spec-assumed with_end_user does not send the user ID on the OpenAI Responses protocol | other | Local AI review | Not yet |
| [CRF-005](./005-stale-dead-code-and-docs-after-migration.md) | Dead branches, stale comments and tests tied to the old API left after the RubyLLM 2.1 migration | doc-comment | Local AI review | AGENTS.md |
| [CRF-006](./006-untested-paused-chat-guard.md) | Paused-chat guard added without a test that exercises it | test-gap | GitHub Copilot (PR #499) | AGENTS.md |
| [CRF-007](./007-docs-not-updated-after-review-fix.md) | Docs kept describing behaviour that a review fix had changed | doc-comment | GitHub Copilot (PR #499) | AGENTS.md |
| [CRF-008](./008-leader-lead-in-sentence-dropped.md) | Leader prompt lead-in sentence dropped when splitting the template | convention-violation | Local AI review | Not yet |
| [CRF-009](./009-unvalidated-instructions-value-object.md) | Instructions value object and apply_instructions accepted invalid input silently | error-handling | Local AI review | AGENTS.md |
| [CRF-010](./010-prompt-caching-test-gaps.md) | Prompt caching tests missed cache stability, explicit profiles and the end-to-end payload | test-gap | Local AI review | AGENTS.md |
| [CRF-011](./011-cache-docs-overstated-behaviour.md) | Prompt caching docs and comments described behaviour more narrowly or strongly than the code | doc-comment | Local AI review | AGENTS.md |
| [CRF-012](./012-prompt-caching-simplifications.md) | Hand-written branching where a single path or data mapping suffices | readability | Local AI review | Not yet |
| [CRF-013](./013-settings-view-nil-model-profile.md) | Settings page crashed when web search was on and no main model profile was set | edge-case | Local AI review | Not yet |
| [CRF-014](./014-web-search-truncated-answer-and-broad-rescue.md) | Truncated web search answers counted as success, and the rescue hid plugin errors | error-handling | Local AI review | Not yet |
| [CRF-015](./015-citation-type-invariant-gaps.md) | Web citation types left invariants unenforced at their edges | convention-violation | Local AI review | Not yet |
| [CRF-016](./016-web-search-docs-overstated-support.md) | Web search docs overstated OpenAI support and omitted the Think-model case | doc-comment | Local AI review | Not yet |
| [CRF-017](./017-web-search-test-gaps.md) | Web search tests skipped the negative routing path, read-only mode and the real payload | test-gap | Local AI review | Not yet |
| [CRF-018](./018-web-search-simplifications.md) | Repeated expressions and a dead initial value in the web search change | readability | Local AI review | Not yet |
| [CRF-019](./019-regex-html-stripping-in-test.md) | Test stripped script blocks from HTML with a regular expression | test-gap | GitHub CodeQL (PR #505) | Not yet |
| [CRF-020](./020-shutdown-race-widened-by-reaction-call.md) | A slow reaction call between the shutdown check and the queue push lost messages | edge-case | Local AI review | Not yet |
| [CRF-021](./021-discord-unknown-emoji-ignored-as-missing-reaction.md) | Discord "Unknown Emoji" error ignored as if it meant a missing reaction | error-handling | Local AI review | Not yet |
| [CRF-022](./022-progress-rescue-too-broad.md) | Progress reporter rescued every StandardError from the adapter and trusted its return value | error-handling | Local AI review | AGENTS.md |
| [CRF-023](./023-progress-docs-inaccurate.md) | Progress docs described the plan line, the no-step case and permissions inaccurately | doc-comment | Local AI review | Not yet |
| [CRF-024](./024-progress-test-gaps.md) | Progress tests could not fail or did not confirm the failure they simulated | test-gap | Local AI review | Not yet |
| [CRF-025](./025-progress-docs-claims-corrected.md) | Progress docs and a test claimed behaviour the code does not have | doc-comment | User review | Not yet |
| [CRF-026](./026-blank-slack-markdown-body.md) | Slack markdown body guard let blank and non-String text through | edge-case | Local AI review | Not yet |
| [CRF-027](./027-delivery-failure-reported-as-generation-failure.md) | Answer delivery failure reported to the user as a generation failure | error-handling | Local AI review | Not yet |
| [CRF-028](./028-slack-markdown-docs-overstated.md) | Plain-notice docs overstated the formatting, and a wiki link was broken | doc-comment | Local AI review | Not yet |
| [CRF-029](./029-slack-markdown-test-gaps.md) | Slack markdown tests skipped the progress payload end to end and compared JSON strings | test-gap | Local AI review | Not yet |
| [CRF-030](./030-mutable-unvalidated-link-format.md) | IssueLinkFormatter::Format was a mutable Struct without validation | convention-violation | Local AI review | Not yet |
| [CRF-031](./031-duplicated-slack-chunk-posting.md) | Slack rich and plain senders duplicated the chunk-posting loop | readability | Local AI review | Not yet |
| [CRF-032](./032-adr-cause-diverged-from-research.md) | ADR and CSS comments described a cause and alternatives that research did not record | doc-comment | Local AI review | AGENTS.md |
| [CRF-033](./033-css-scanner-test-silent-misparse.md) | CSS source-scan test misparsed unsupported constructs silently and had bypassable negative checks | test-gap | Local AI review | AGENTS.md |
| [CRF-034](./034-layout-css-test-duplication.md) | Layout CSS test re-parsed the stylesheet per lookup and duplicated selector constants | readability | Local AI review | Not yet |
| [CRF-035](./035-environment-dependent-and-vacuous-table-tests.md) | Table class tests pinned Redmine-version markup, matched the wrong element and had narrow negative checks | test-gap | Local AI review | Not yet |
| [CRF-036](./036-parser-guard-skipped-unrelated-init.md) | Early return for a missing Markdown parser silently skipped initialization that no longer needed it | error-handling | Local AI review | Not yet |
| [CRF-037](./037-adr-misattributed-quote-and-stale-comments.md) | ADR quoted a decision from the wrong source; comments and promotion fields were inaccurate | doc-comment | Local AI review | Not yet |
| [CRF-038](./038-streaming-parser-dropped-explicit-left-alignment.md) | Streaming Markdown parser dropped explicit left alignment, breaking RTL parity with the server renderer | edge-case | GitHub Copilot (PR #525) | Not yet |
| [CRF-039](./039-adr-called-streaming-display-server-rendered.md) | ADR listed the browser-rendered streaming display among server-rendered tables | doc-comment | GitHub Copilot (PR #525) | Not yet |
| [CRF-040](./040-generation-cleanup-left-edit-view-hidden.md) | Generation cleanup un-hid the result area but not the view that startEdit had hidden | edge-case | Local AI review | Not yet |
| [CRF-041](./041-finalize-mutated-dom-before-guard.md) | Finalize mutated the DOM before the guard that could reject it | error-handling | Local AI review | Not yet |
| [CRF-042](./042-test-dom-derived-from-code-not-erb.md) | Test DOM and assertions were derived from the code instead of the real markup | test-gap | Local AI review | Not yet |
| [CRF-043](./043-comments-described-narrower-scopes.md) | Comments described narrower scopes than the code they annotate | doc-comment | Local AI review | Not yet |
| [CRF-044](./044-promoted-feedback-rules-narrowed.md) | Promoted feedback rules were narrowed, half-dropped and mis-cited | doc-comment | Local AI review | Not yet |
| [CRF-045](./045-finalize-accepted-detached-pane.md) | Finalize accepted a result area detached together with its whole pane | edge-case | GitHub Copilot (PR #526) | Not yet |
| [CRF-046](./046-sse-try-wrapped-data-read.md) | SSE try block wrapped reading the event data, not only the parse | error-handling | GitHub Copilot (PR #526) | Not yet |
| [CRF-047](./047-client-swap-failures-unhandled.md) | Saved-report swap and chart loading failed silently in the browser | error-handling | Local AI review | Not yet |
| [CRF-048](./048-redmine-version-matrix-chart-loading.md) | Chart.js loading ignored Redmine 6.0 (no importmap) and the overview page | edge-case | Local AI review | Not yet |
| [CRF-049](./049-dom-and-index-boundaries.md) | Observer-added export links, observer root node and index 0 boundaries were missed | edge-case | Local AI review | Not yet |
| [CRF-050](./050-value-object-and-union-checks-incomplete.md) | New chart value objects and Chart\|Unavailable results skipped the CRF-003/CRF-009 checks | convention-violation | Local AI review | AGENTS.md |
| [CRF-051](./051-chart-tests-vacuous-or-one-sided.md) | Chart tests passed without the guard, diverged between Ruby and JS, and skipped call sites | test-gap | Local AI review | AGENTS.md |
| [CRF-052](./052-chart-comments-described-other-behaviour.md) | Chart comments and docs described behaviour the code does not have | doc-comment | Local AI review | Not yet |
| [CRF-053](./053-html-block-directives-caused-500.md) | Directives inside CommonMark HTML blocks made every report render fail with HTTP 500 | edge-case | Local AI review | Not yet |
| [CRF-054](./054-stream-and-chart-failures-swallowed.md) | Stream completion, swap and chart failures were swallowed or invisible in the browser and the controller | error-handling | Local AI review | Not yet |
| [CRF-055](./055-union-and-value-object-checks-missed-again.md) | Union returns and late-added value objects skipped the case/else and invariant checks again | convention-violation | Local AI review | Not yet |
| [CRF-056](./056-chart-heads-only-in-one-erb-branch.md) | Chart heads were loaded only in the saved-report branch of the overview partial | edge-case | Local AI review | Not yet |
| [CRF-057](./057-guard-and-sse-contract-test-gaps.md) | Resolver guards were unreachable from tests and the SSE contract was tested only through stubs | test-gap | Local AI review | Not yet |
| [CRF-058](./058-doughnut-era-and-pre-swap-docs-survived.md) | Doughnut-era and pre-swap docs survived in specs, wiki and comments | doc-comment | Local AI review | Not yet |
| [CRF-059](./059-report-visibility-narrower-than-generation.md) | Report visibility was narrower than the permission that generates and lists reports | permission | GitHub Copilot (PR #528) | Not yet |
| [CRF-060](./060-js-scanner-missed-ruby-html-block-fix.md) | The JS directive scanner missed the HTML-block fix made to the Ruby scanner | convention-violation | GitHub Copilot (PR #528) | AGENTS.md |
| [CRF-061](./061-async-browser-work-outlived-its-target.md) | Late async work in the browser acted on targets that had been replaced or reused | edge-case | GitHub Copilot (PR #528) | AGENTS.md |
| [CRF-062](./062-chart-values-only-in-pixels.md) | Chart labels and counts were available only as pixels | other | GitHub Copilot (PR #528) | Not yet |
| [CRF-063](./063-pdf-table-tests-could-not-fail.md) | PDF table tests could not fail against the bug they claimed to catch | test-gap | Local AI review | Not yet |
| [CRF-064](./064-pdf-images-silently-dropped.md) | Images silently dropped from the PDF and a marker raise without diagnostic | error-handling | Local AI review | Not yet |
| [CRF-065](./065-screen-bypassed-shared-conversion.md) | Screen renderer kept a fast path that bypassed the shared conversion | convention-violation | Local AI review | Not yet |
| [CRF-066](./066-rbpdf-docs-stale-and-unsourced.md) | Chart helper comment and rbpdf claims described the earlier design or nothing checkable | doc-comment | Local AI review | Not yet |
| [CRF-067](./067-utf8-trim-not-tied-to-truncation.md) | UTF-8 trailing-byte repair was not tied to Redmine's cut and broke on short input | edge-case | Local AI review | Not yet |
| [CRF-068](./068-preview-return-not-type-checked.md) | Redmine's Markdown preview return value was not consumed as a union | convention-violation | Local AI review | Not yet |
| [CRF-069](./069-caller-rescues-swallowed-new-error.md) | Existing broad rescues in callers swallowed the new error from the shared attachment path | error-handling | Local AI review | AGENTS.md |
| [CRF-070](./070-office-notice-tests-one-sided.md) | Office notice and metadata tests covered only the positive side or one layer | test-gap | Local AI review | Not yet |
| [CRF-071](./071-office-docs-diverged-from-research.md) | Office attachment docs and YARD diverged from research and the logger's behaviour | doc-comment | Local AI review | Not yet |
| [CRF-072](./072-prompt-template-yaml-boundary-unvalidated.md) | PromptTemplate validated input_variables but not the rest of its YAML boundary | convention-violation | Local AI review | Not yet |
| [CRF-073](./073-llm-rescues-turned-new-error-into-cached-results.md) | Llm#wiki_summary and #project_health_report turned the new ArgumentError into saved or served results | error-handling | Local AI review | Not yet |
| [CRF-074](./074-documentation-agent-backstory-not-formatted.md) | DocumentationAgent#backstory returned the PromptTemplate object instead of its text | edge-case | Local AI review | Not yet |
| [CRF-075](./075-prompt-template-tests-vacuous-and-overstated.md) | Log assertions matched fixed text, a helper absorbed bad input and callers coverage was overstated | test-gap | Local AI review | Not yet |
| [CRF-076](./076-adr-reason-contradicted-research-and-wiki-uncited.md) | ADR rejected-alternative reason contradicted research R-007, and the wiki claim had no source ID | doc-comment | Local AI review | Not yet |
| [CRF-077](./077-move-tests-vacuous-and-fixture-dom-not-from-erb.md) | "Move" tests passed without the move, and the fixture DOM did not match what the ERB renders | test-gap | Local AI review | AGENTS.md |
| [CRF-078](./078-jsdoc-still-said-below-the-textarea.md) | JSDoc kept the old placement wording after the placement changed | doc-comment | Local AI review | Not yet |
| [CRF-079](./079-jstoolbar-test-dom-builder-copied-three-times.md) | The jsToolBar DOM builder was copied into three test files | readability | Local AI review | Not yet |
| [CRF-080](./080-copied-sidebar-css-outranked-plugin-rules.md) | Copied #sidebar CSS rules outranked the plugin's own rules, and print and touch behaviour were not carried over | edge-case | Local AI review | Not yet |
| [CRF-081](./081-popup-layout-saved-from-unvalidated-measurements.md) | Popup layout was saved from measurements and fitted values that were not valid saved values | edge-case | Local AI review | Not yet |
| [CRF-082](./082-popup-state-set-before-action-and-pending-not-released.md) | Popup state was saved before the action succeeded, and a startup error left the chat hidden | error-handling | Local AI review | Not yet |
| [CRF-083](./083-history-jump-changed-sidebar-fold-state-in-popup.md) | A shared history action changed the sidebar fold state while the chat was the popup | edge-case | Local AI review | Not yet |
| [CRF-084](./084-popup-css-and-parser-tests-missed-contract.md) | Popup CSS tests covered only stacking, the test parser misread some constructs, and fixtures and listeners leaked | test-gap | Local AI review | Not yet |
| [CRF-085](./085-popup-docs-and-comments-stated-more-than-the-code-did.md) | Popup ADR, research and comments described tooltips as modals and overstated what was saved | doc-comment | Local AI review | Not yet |
| [CRF-086](./086-popup-icon-only-links-lost-accessible-name.md) | Popup icon-only links lost their accessible name when the tooltip was removed | convention-violation | GitHub Copilot | Not yet |
| [CRF-087](./087-popup-drag-marked-moved-on-zero-delta.md) | Popup drag was marked as moved on a pointermove with no coordinate change | edge-case | GitHub Copilot | Not yet |
| [CRF-088](./088-collection-setters-written-before-save.md) | Collection setters wrote to the database before save, so a failed save left the change behind | error-handling | Local AI review | Not yet |
| [CRF-089](./089-unvalidated-list-arguments-and-permission-types.md) | List arguments and the permission argument were coerced or accepted without checking their types | error-handling | Local AI review | Not yet |
| [CRF-090](./090-category-lookup-leaked-hidden-project.md) | update_category revealed the project id of a category the caller could not see | permission | Local AI review | Not yet |
| [CRF-091](./091-weak-and-vacuous-tests-in-project-management-tools.md) | Tests asserted an outcome another layer already guaranteed, or could not tell whether the guard ran | test-gap | Local AI review | Not yet |
| [CRF-092](./092-project-management-docs-overstated-the-guard-scope.md) | ADR, wiki, research and comments described the guard, defaults, and Redmine behaviour more broadly or differently than the code | doc-comment | Local AI review | Not yet |
| [CRF-093](./093-boolean-tool-arguments-accepted-without-type-check.md) | Boolean tool arguments were accepted or ignored without checking their type | error-handling | GitHub Copilot (PR #549) | Not yet |
| [CRF-094](./094-new-context-code-inside-catch-all-rescue-and-silent-writer-fallback.md) | New completion-context code ran inside a catch-all rescue, and the writer silently fell back to the current user | error-handling | Local AI review | Not yet |
| [CRF-095](./095-journal-edit-aids-fell-back-to-page-controls-and-left-half-built-forms.md) | Journal edit aids fell back to page-level controls and left half-built forms behind | error-handling | Local AI review | Not yet |
| [CRF-096](./096-journal-edit-tests-asserted-what-another-layer-guaranteed.md) | Journal edit tests asserted what another layer guaranteed, or missed the guard | test-gap | Local AI review | Not yet |
| [CRF-097](./097-journal-edit-comments-and-docs-lagged-the-code.md) | Comments, JSDoc, wiki pages and an ADR lagged the journal edit code | doc-comment | Local AI review | Not yet |
| [CRF-098](./098-completion-init-ran-outside-the-destroy-guard.md) | Completion init() ran outside the guard that destroys the instance on failure | error-handling | GitHub Copilot (PR #552) | Not yet |
| [CRF-099](./099-session-tests-vacuous-and-incomplete.md) | Session persistence tests asserted what they had just written and left a spec scenario and helper failure modes uncovered | test-gap | Local AI review | Not yet |
| [CRF-100](./100-session-test-comments-overstated-store-behaviour.md) | Comments overstated the cookie store's behaviour and omitted why nested session hashes are shared | doc-comment | Local AI review | Not yet |
| [CRF-101](./101-wiki-kept-overstated-cookie-store-claim.md) | Wiki page kept the overstated cookie store claim already corrected in the test comments | doc-comment | GitHub Copilot (PR #569) | Not yet |
| [CRF-102](./102-oc-var-scan-tests-missed-equivalent-spellings.md) | Open Color scan tests missed equivalent spellings and unmodelled CSS | test-gap | Local AI review | Not yet |
| [CRF-103](./103-oc-fallback-docs-and-comments-inexact.md) | Open Color fallback ADR and CSS comments were inexact | doc-comment | Local AI review | Not yet |
| [CRF-104](./104-oc-test-helpers-left-in-test-file-and-duplicated.md) | Open Color test helpers lived in a test file and duplicated a scan loop | readability | Local AI review | Not yet |
| [CRF-105](./105-css-parser-looped-on-unclosed-style-rule.md) | CSS test parser looped forever on an unclosed style rule | test-gap | GitHub Copilot (PR #572) | Not yet |
| [CRF-106](./106-issue-form-aids-swallowed-attach-errors.md) | Issue form aids swallowed attach errors and left half-released state behind | error-handling | Local AI review | Not yet |
| [CRF-107](./107-teardown-paths-missed-paused-state-and-ownership.md) | New teardown paths missed paused state, request ownership and the project the siblings use | edge-case | Local AI review | Not yet |
| [CRF-108](./108-rerender-tests-negative-only-and-fixtures-not-from-erb.md) | Re-render tests had negative-only assertions and fixtures that did not follow the ERB | test-gap | Local AI review | Not yet |
| [CRF-109](./109-adr-and-wiki-overstated-and-skipped-ingest-rules.md) | ADR-073 and the wiki overstated scope, rewrote research alternatives and skipped ingest rules | doc-comment | Local AI review | Not yet |
| [CRF-110](./110-release-stopped-at-first-throwing-part.md) | Releasing a render stopped at the first part whose destroy threw | error-handling | GitHub Copilot (PR #574) | AGENTS.md |
| [CRF-111](./111-rerender-restored-toggle-from-shared-storage-key.md) | Re-render restored the description toggle from a storage key shared with the notes toggle | edge-case | GitHub Copilot (PR #574) | Not yet |
| [CRF-112](./112-wiki-completion-catch-all-rescue-kept.md) | Wiki completion kept a catch-all rescue next to the narrowed one, on two layers | error-handling | Local AI review | Not yet |
| [CRF-113](./113-adr-overstated-faraday-wrapping.md) | ADR-074 and the wiki said RubyLLM 2.2 never lets Faraday errors through | doc-comment | Local AI review | Not yet |
| [CRF-114](./114-timeout-tests-missed-branches-and-real-middleware.md) | Timeout tests missed the non-ConnectionError branch and most real-middleware paths | test-gap | Local AI review | Not yet |
| [CRF-115](./115-duplicated-timeout-predicate-and-fixture-nits.md) | Timeout predicate and log wording copied into three places, plus test fixture nits | readability | Local AI review | Not yet |
| [CRF-116](./116-scope-argument-not-checked.md) | Access scope accepted any object that answers admin? | edge-case | Local AI review | Not yet |
| [CRF-117](./117-highest-impact-consumer-of-guard-untested.md) | The LLM call was not tested behind the new session guard | test-gap | Local AI review | Not yet |
| [CRF-118](./118-access-change-comments-and-records-incomplete.md) | Access rule change left the cause, the action comment and a translation out | doc-comment | Local AI review | Not yet |
| [CRF-119](./119-duplicated-scoped-lookup-and-unused-factory.md) | The scoped lookup was written twice and an existing factory was not used | readability | Local AI review | Not yet |
| [CRF-120](./120-sub-issue-permission-tests-missed-success-paths-and-guard.md) | Sub-issue permission tests missed the non-admin success paths, one guard and the MCP entry point | test-gap | Local AI review | AGENTS.md |
| [CRF-121](./121-sub-issue-permission-docs-and-yard-inexact.md) | Sub-issue permission YARD, ADR, wiki and tool description were inexact or incomplete | doc-comment | Local AI review | Not yet |
| [CRF-122](./122-sub-issue-permission-check-duplicated-in-three-places.md) | The add_issues and manage_subtasks check was written in three places and the test member setup in five | readability | Local AI review | Not yet |
| [CRF-123](./123-sub-issue-403-page-inserted-as-draft.md) | The sub-issue generator inserted a 403 page into the issue screen as if it were a draft | error-handling | Local AI review | Not yet |
| [CRF-124](./124-blank-enum-value-raised-in-authorization-check.md) | A blank command_type or user_scope raised in the authorization check and gave a 500 | error-handling | Local AI review | Not yet |
| [CRF-125](./125-new-before-action-guard-masked-by-other-guards-in-tests.md) | Tests for the new authorize_ai_helper guard were masked by other guards | test-gap | Local AI review | Not yet |
| [CRF-126](./126-custom-command-docs-overstated-admin-and-list-behaviour.md) | Custom command docs overstated admin access, the lists and the 404 | doc-comment | Local AI review | Not yet |
| [CRF-127](./127-custom-command-helpers-duplicated-in-model-controller-and-tests.md) | Custom command rule and test member setup were duplicated | readability | Local AI review | Not yet |
| [CRF-128](./128-redmine-check-reproduced-only-in-part.md) | Redmine's field checks were reproduced in part, so a comment-only user could change custom fields and the tracker workflow was read too late | permission | Local AI review | Not yet |
| [CRF-129](./129-issue-write-docs-claimed-unreachable-branch.md) | Issue write authorization docs claimed a check could never fail alone and named the wrong cause | doc-comment | Local AI review | AGENTS.md |
| [CRF-130](./130-issue-write-tests-missed-second-conditions.md) | Issue write authorization tests never drove the second condition of two-part guards or a renamed argument | test-gap | Local AI review | AGENTS.md |
| [CRF-131](./131-user-refusals-raised-and-dropped-custom-field.md) | Issue write tools raised on user-caused refusals and silently dropped a custom field not enabled for the issue | error-handling | Local AI review | Not yet |
| [CRF-132](./132-issue-write-checks-and-test-setup-duplicated.md) | Issue write checks repeated a 13-argument call and the visibility rule, and tests repeated the member setup | readability | Local AI review | AGENTS.md |
| [CRF-133](./133-tool-arguments-silently-widened-results.md) | User tools accepted arguments that widened the result or raised | edge-case | Local AI review | Not yet |
| [CRF-134](./134-tool-descriptions-did-not-match-behaviour.md) | Tool descriptions and YARD did not match what the user tools do | doc-comment | Local AI review | Not yet |
| [CRF-135](./135-user-tools-tests-missed-entry-points-and-controls.md) | User tools tests missed the MCP refusal and visibility paths and a capture control | test-gap | Local AI review | Not yet |
| [CRF-136](./136-user-tools-copied-value-formatter.md) | User tools copied the refused-value formatter and repeated test code | readability | Local AI review | Not yet |
| [CRF-137](./137-permission-override-raised-on-string-action.md) | Permission override raised on a String action that Redmine answers false for | edge-case | Local AI review | Not yet |
| [CRF-138](./138-nil-delegation-test-passed-without-super.md) | Tests of the nil action passed even if the override answered by itself | test-gap | Local AI review | Not yet |
| [CRF-139](./139-permission-list-built-on-every-check.md) | Permission check built a filtered permission list on every call | performance | Local AI review | Not yet |
| [CRF-140](./140-permission-list-constant-copied-across-tests.md) | The AI Helper permission list was written out in three test files | readability | Local AI review | AGENTS.md |
| [CRF-141](./141-unroutable-hash-error-message-carried-records.md) | A routing error message carried the records the change was meant to keep out | security | Local AI review | Not yet |
| [CRF-142](./142-event-url-comments-and-adr-misstated-behaviour.md) | Comment, description and ADR misstated how event_url and the returned path behave | doc-comment | Local AI review | Not yet |
| [CRF-143](./143-activity-url-tests-missed-failure-entry-point-and-were-duplicated.md) | Activity URL tests missed the failure path through MCP and duplicated the MCP call | test-gap | Local AI review | Not yet |
| [CRF-144](./144-max-tokens-inputs-and-chat-stubs-copied.md) | Invalid max_tokens inputs and provider chat stubs were copied across tests | readability | Local AI review | AGENTS.md |
| [CRF-145](./145-controller-ran-model-validators.md) | The controller ran the model validators by hand | readability | Local AI review | Not yet |
| [CRF-146](./146-max-tokens-accept-and-repair-paths-untested.md) | Tests of the max_tokens validation missed the accept and repair paths | test-gap | Local AI review | Not yet |
| [CRF-147](./147-invalid-stored-max-tokens-ignored-silently.md) | A stored max_tokens of 0 or less was ignored without a log line | error-handling | Local AI review | Not yet |
| [CRF-148](./148-anthropic-default-cap-described-loosely.md) | The Anthropic max_tokens sent without a cap was called a library default | doc-comment | Local AI review | AGENTS.md |
| [CRF-149](./149-chat-setup-copied-in-three-providers.md) | Chat setup steps were copied in three providers | readability | Local AI review | Not yet |
| [CRF-150](./150-unchanged-behaviour-claim-omitted-known-exception.md) | Docs said behaviour was unchanged and narrowed a library claim without checking | doc-comment | Local AI review | Not yet |
| [CRF-151](./151-protocol-tests-did-not-pin-destination-and-entry-points.md) | Protocol tests did not pin the request host, the ignored case or the connection-test path | test-gap | Local AI review | Not yet |
| [CRF-152](./152-stale-names-and-duplicated-rules-in-new-code.md) | A comment named a nonexistent method and the same rule was written in several places | readability | Local AI review | Not yet |
| [CRF-153](./153-select-fixture-lacked-the-option-under-test.md) | A select fixture lacked the option a test assigned, so the gemini case checked nothing | test-gap | GitHub Copilot | Not yet |
| [CRF-154](./154-catch-all-rescues-in-callers-hid-visibility-errors.md) | Catch-all rescues in callers turned visibility errors into empty results | error-handling | Local AI review | Not yet |
| [CRF-155](./155-version-estimated-hours-summed-invisible-issues.md) | version_info summed the estimated hours of issues the viewer cannot see | permission | Local AI review | Not yet |
| [CRF-156](./156-visibility-tests-missed-paths-and-could-not-fail.md) | Visibility tests skipped the date and version paths, one could not fail, and two were weak | test-gap | Local AI review | Not yet |
| [CRF-157](./157-adr-and-comments-diverged-from-code-and-research.md) | ADR-085, research, YARD and wiki text diverged from the code and from research.md | doc-comment | Local AI review | Not yet |
| [CRF-158](./158-spent-time-omission-written-four-ways-and-test-setup-duplicated.md) | The spent-time omission and the member-login test setup were written several different ways | readability | Local AI review | Not yet |
| [CRF-159](./159-journal-count-test-missed-role-hidden-custom-field-changes.md) | Journal-count test covered private notes but not role-hidden custom-field changes | test-gap | GitHub Copilot | Not yet |
| [CRF-160](./160-send-failures-missed-response-parsing-errors.md) | SEND_FAILURES missed the response-parsing errors of Net::HTTP | error-handling | Local AI review | AGENTS.md |
| [CRF-161](./161-tests-raced-the-gems-periodic-flush-thread.md) | Send-failure tests could race the Langfuse gem's periodic flush thread | test-gap | Local AI review | Not yet |
| [CRF-162](./162-failure-matrix-did-not-match-requirement-or-label.md) | The failure matrix skipped FR-009 kinds for #chat and its label overstated where sends failed | test-gap | Local AI review | Not yet |
| [CRF-163](./163-langfuse-failure-docs-overstated-scope.md) | README, ADR and comments overstated what the Langfuse send-failure handling covers | doc-comment | Local AI review | AGENTS.md |
| [CRF-164](./164-langfuse-test-helper-manual-teardown-and-lax-input.md) | The Langfuse test helper needed manual teardown in every caller and accepted any class | readability | Local AI review | AGENTS.md |
| [CRF-165](./165-e2e-setup-and-teardown-hid-causes.md) | E2E setup was not repeatable and its teardown and reporters hid or replaced the real error | error-handling | Local AI review | Not yet |
| [CRF-166](./166-e2e-assertions-could-pass-vacuously.md) | E2E assertions and recorder checks could pass without the behaviour they claim to verify | test-gap | Local AI review | Not yet |
| [CRF-167](./167-e2e-docs-and-comments-overstated.md) | E2E docs and comments claimed more isolation and coverage than the code gives | doc-comment | Local AI review | Not yet |
| [CRF-168](./168-relative-root-test-helper-not-used-and-restore-inexact.md) | The shared relative-root test helper was bypassed by three functional tests and restored state inexactly | test-gap | Local AI review | Not yet |
| [CRF-169](./169-js-and-unit-tests-had-no-op-and-duplicate-cases.md) | Some new tests checked nothing, repeated each other or leaked page state | test-gap | Local AI review | Not yet |
| [CRF-170](./170-wiki-completion-endpoint-missing-guard.md) | Wiki completion posted to `undefined` when `config.endpoint` was missing | error-handling | Local AI review | Not yet |
| [CRF-171](./171-backstory-link-instruction-without-root-path.md) | Two agent backstories still told the LLM to start links with "/" | edge-case | Local AI review | Not yet |
| [CRF-172](./172-adr-and-comments-diverged-from-research-and-code.md) | ADR-088 and several comments did not match research, code or each other | doc-comment | Local AI review | Not yet |
| [CRF-173](./173-secret-filter-docs-overstated-scope.md) | Secret log filter docs overstated what the filters cover (MySQL SQL text, core parameters) | doc-comment | Local AI review | Not yet |
| [CRF-174](./174-secret-filter-test-teardown-and-contract-gaps.md) | Secret filter tests had a nil-absorbing `&.`, a single-failure teardown and a half-tested contract | test-gap | Local AI review | Not yet |
