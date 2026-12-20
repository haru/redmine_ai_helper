---
title: Project Health Report
type: component
sources: [S002, S003, S011, S038, S049, S050, S051, S054, S079, S082]
updated: 2026-12-16
---

# Project Health Report

Generates a comprehensive overview of a project's status — metrics such as open
issues, closed issues, and overall health (S002). Reports can be exported to
Markdown and PDF (S002).

> Provenance: detail below is from the DeepWiki doc (S011); `get_metrics` is
> corroborated by the README (S002).

## Generation

`ProjectAgent` (a [worker agent](./multi-agent-architecture.md)) orchestrates
generation with a **dual-pattern** strategy (S011):

- **Version-based**: when the project has open versions, it iterates each,
  pulling metrics via `ProjectTools#get_metrics` (S011).
- **Time-period**: with no open versions, it aggregates metrics over fixed
  windows — "Last 1 Week", "Last 1 Month" (S011).
- **Both** patterns append commit/author activity via
  `ProjectMetricsCalculator#calculate_repository_metrics` (S011), only for a viewer holding
  `view_changesets` (S079).

Data is gathered across issues, versions, and repository activity: `ProjectTools`
(see [Tool System](./tool-system.md)) collects the metrics, `ProjectAgent`
decides what to fetch from project state (S011). Separate YAML prompt templates
in `assets/prompt_templates/project_agent/` guide the version-based vs.
time-period analyses, with localized variants (S011). Generation and comparison
are deeper-reasoning tasks, so they use the optional
[Think Model](./think-model.md) profile when configured (S003).

## Storage & history

Reports are saved automatically to the `AiHelperHealthReport` model — raw
Markdown, the project and triggering user, and structured metrics as JSON (via
`metrics_hash` accessors); scopes handle project filtering and permission-based
visibility, and a `deletable?` check gates deletion (S011). `visible?` is
admin or `view_ai_helper` on the project, the same permission that generates
and lists reports, so non-members on public projects whose Non member role has
it can open and export reports too (S054, ADR-060). You can review past
reports to track progress (S002).

Stored reports are **editable** by holders of `:edit_ai_helper_health_reports`;
the table also keeps the original body, last editor/time and `lock_version`,
and edited reports are marked everywhere — see
[Health Report Editing](./health-report-editing.md) (S038).

## Comparison

Select two historical reports (radio buttons) to trigger
`health_report_comparison`; `ProjectAgent` runs the analysis and the result is
**streamed over SSE**, with the `AiHelperComparison` JS class applying
incremental UI updates as tokens arrive (S011).

## Charts

Feature 078 lets a report body carry one-line chart directives drawn from the
metrics stored with the report (S051, ADR-058). Syntax, rendering paths,
export zip and gotchas: [Health Report Charts](./health-report-charts.md).

## Export, UI & REST API

PDF and Markdown-zip export, server-side `md_to_html` rendering, the master-detail view and the `POST .../health_report.json` REST API are on [Health Report Export, UI & REST API](./health-report-export-and-api.md) (S002, S011, S038, S049, S051).

## Field-level visibility

`get_metrics` and the repository entries follow the viewer's permissions, and the report prompts
omit absent data instead of reporting zeros; see
[Field-Level Visibility of AI Helper Data](./issue-data-field-visibility.md) (S079). The metrics are
limited to what the requesting user may see when a report is created. Who may read a saved report
does not change: every user who can use AI Helper in the project can read it, so a report created by
a user with more permissions stays readable by users with fewer.

## Related

- The history refresh requests a server-generated URL (`data-history-url`), correct under a subdirectory deployment: [Browser Requests Use Server-Generated URLs](./browser-requests-server-generated-urls.md) (S082).
- [Health Report Charts](./health-report-charts.md) ·
  [Multi-Agent Architecture](./multi-agent-architecture.md) ·
  [Tool System](./tool-system.md) · [Think Model](./think-model.md) ·
  [Plugin Overview](./plugin-overview.md) ·
  [Health Report Editing](./health-report-editing.md) ·
  [Health Report Markdown Rendering](./health-report-markdown-rendering.md) ·
  [Health Report Detail Pane Layout](./health-report-detail-pane-layout.md) ·
  [Health Report Generation Completion](./health-report-generation-completion.md)
