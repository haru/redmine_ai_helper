---
title: Issue AI Features
type: component
sources: [S014, S017, S021, S035, S061, S064, S068, S075, S077, S079, S082]
updated: 2026-12-16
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

A fill-in-the-middle overlay for the description and notes fields, fed by `IssueReadAgent` or `WikiAgent#generate_wiki_completion`. Request handling, comment edit forms and re-render resilience are on [Issue Inline Completion](./issue-inline-completion.md) (S014).

## Related

- Sub-issue assignee reload and wiki completion use server-generated URLs; LLM links carry the root path: [Browser Requests Use Server-Generated URLs](./browser-requests-server-generated-urls.md) · [Root Path in LLM Link Instructions](./subdirectory-llm-link-root-path.md) (S082).
- [Multi-Agent Architecture](./multi-agent-architecture.md) ·
  [Think Model](./think-model.md) · [Vector Search](./vector-search.md) ·
  [Tool System](./tool-system.md) · [Plugin Overview](./plugin-overview.md) ·
  [Inline Completion Request Flow](./inline-completion-request-flow.md) ·
  [Issue Summary Instructions & Role Gating](./issue-summary-instructions-role-gating.md) ·
  [Issue Summary Instructions: Prompt Template & Settings](./issue-summary-instructions-prompt-template.md)

## Field-level visibility of the issue data

The issue data these features send to the LLM follows Redmine's visibility for the current user;
see [Field-Level Visibility of AI Helper Data](./issue-data-field-visibility.md) (S079).
