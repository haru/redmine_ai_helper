---
title: Issue AI Features
type: component
sources: [S014, S017, S021, S035, S061, S064, S068, S075, S077, S079]
updated: 2026-12-12
---

# Issue AI Features

A family of issue-centric features, mostly driven by `IssueReadAgent`
(renamed from `IssueAgent`, S017; a [worker agent](./multi-agent-architecture.md))
with per-feature prompt templates under `assets/prompt_templates/issue_read_agent/`
(S014, S017).

> Provenance: DeepWiki auto-generated doc (S014); `think_chat`, `structured_chat`,
> `find_similar_issues`, and `AiHelperSummaryCache` corroborate other pages.

## Summarization

`IssueReadAgent#issue_summary` loads the `summary` template and passes issue data —
plus attachments (text, images, PDFs) as file paths — to `chat` (S014; see
[Multi-modal File Support](./multi-modal-file-support.md)). Results are cached in
`AiHelperSummaryCache` (`issue_cache` read, `update_issue_cache` write), checked
before any LLM call (S014). The prompt enforces a strict format (overall summary,
bullets, a TODOs section) and a **prompt-injection defense**: the model is told
to *ignore meta-instructions embedded in the issue data* (S014).

A project-level `issue_summary_instructions` setting (same family as
`issue_draft_instructions` below) steers this summary, and when set, the
issue JSON is additionally enriched with the role names of the author,
assignee, and commenters, resolved via one `Member` bulk query so both users
and groups work — see
[Issue Summary Instructions & Role Gating](./issue-summary-instructions-role-gating.md)
for the role resolution and gating rule, and
[Issue Summary Instructions: Prompt Template & Settings](./issue-summary-instructions-prompt-template.md)
for the zero-prompt-diff mechanism (S035).

The issue data lists journals oldest first (`reorder(:created_on, :id)`, the
same order as Redmine's issue screen): `IssueJson#generate_issue_data` was
fixed for issue #597 (#598), and the vector content analyzer's prompt
(`IssueContentAnalyzer#build_prompt`, reached from vector data creation and the
similar-issue query) for issue #599 (S077); see
[Finding Row-Order Dependent Tests](./row-order-dependent-tests.md) for how
unordered-read hazards are exposed and were found.

## Reply drafts

`IssueReadAgent#generate_issue_reply` injects the issue JSON plus a project's
`issue_draft_instructions` (`AiHelperProjectSetting`) into the `generate_reply`
template, and uses **`think_chat`** — the [Think Model](./think-model.md) — for
more coherent drafts (S014).

## Sub-issue generation

Uses the `sub_issues_draft` template with a JSON schema via **`structured_chat`**
(see [structured output](./llm-provider-layer.md)); it builds unsaved `Issue`
objects (`subject`, `description`, `due_date`) for review, driven by the
`AiHelperSubIssues` JS module (S014). Permissions:
[Sub-issue Creation Authorization](./sub-issue-creation-authorization.md) (S068).

## Assignee suggestion

`RedmineAiHelper::AssignmentSuggestion` returns up to 3 suggestions from three
strategies (S014): **history** (`llm.find_similar_issues` → who resolved similar
issues), **workload** (DB open-issue counts, lowest first), and **instruction**
(LLM against project `assignment_suggestion_instructions`).

## Duplicate / similar check & effort estimate

Semantic search over subject + description (`llm.find_similar_issues_by_content`)
runs on issue creation (duplicate check) and on the detail page (scope: current
project / subprojects / all) — see [Vector Search](./vector-search.md) (S014).
When matches exist, `EffortEstimation` computes a `spent_hours` weighted average
by `similarity_score` (S014).

## Inline completion

A fill-in-the-middle experience: `IssueReadAgent` (or
`WikiAgent#generate_wiki_completion`) fetches suggestions from the cursor's
surrounding text via the `inline_completion` template, rendered as an overlay
behind a transparent textarea — description and notes fields only (S014).

Unlike the other features here, completion fires *while typing*, so its requests
must be debounced, deduplicated, aborted when superseded, and bounded by a short
server-side timeout with retries disabled — otherwise stale requests pile up and
block unrelated actions such as saving the issue (S021). See
[Inline Completion Request Flow](./inline-completion-request-flow.md) and
[Completion Request Timeout Policy](./completion-request-timeout-policy.md).

### Comment edit form and comment context

The typo check link and the completion checkbox also appear in the edit form of
a posted comment, and completion for comments always uses the note context with
a newest-first history; when editing, the writer is the comment's author and
only earlier comments are used. Details, validation and failure handling:
[Comment Edit Form Aids](./comment-edit-form-aids.md) (S061).

### Form re-render resilience

Changing the project, tracker, status or parent field re-renders
`#all_attributes`, and `AiHelperIssueFormAids` re-attaches the description
completion, typo check, duplicate check and assignee suggestion per render.
Details: [Issue Form Re-render Resilience](./issue-form-rerender-resilience.md)
(S064).

## Related

- [Multi-Agent Architecture](./multi-agent-architecture.md) ·
  [Think Model](./think-model.md) · [Vector Search](./vector-search.md) ·
  [Tool System](./tool-system.md) · [Plugin Overview](./plugin-overview.md) ·
  [Inline Completion Request Flow](./inline-completion-request-flow.md) ·
  [Issue Summary Instructions & Role Gating](./issue-summary-instructions-role-gating.md) ·
  [Issue Summary Instructions: Prompt Template & Settings](./issue-summary-instructions-prompt-template.md)

## Field-level visibility of the issue data

The issue data built for every feature (`read_issues`, similar issue search, create/update results,
reply, summary and note prompts) follows Redmine's own visibility for `User.current`: other users'
private notes, role-restricted custom fields (values and journal details) and revisions the user
may not see are left out. `spent_hours` and `total_spent_hours` are removed (not zeroed) without
`view_time_entries`, and the similar issues panel then shows no checkbox or hours for that row
(S079; [ADR-085](../../docs/adr/085-ai-helper-data-follows-redmine-field-visibility.md)).
`IssueContentAnalyzer#analyze` takes a required `viewer:` (`nil` for vector data creation drops every
private note; the similar-issue query uses `User.current`). Vector data built before the fix may contain
private note text, because the old analysis sent it to the LLM and `vector:regist` does not analyse
unchanged issues again, so it must be rebuilt (S079).
