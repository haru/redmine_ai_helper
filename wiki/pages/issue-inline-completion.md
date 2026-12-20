---
title: Issue Inline Completion
type: component
sources: [S014, S021, S061, S064]
updated: 2026-12-16
---

# Issue Inline Completion

Split from [Issue AI Features](./issue-ai-features.md) to stay under the
600-word cap.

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
