// Scenario function of every feature id of the catalog (lib/selection.js
// FEATURES). The provider suites pick the ones their provider is a target of,
// so the feature-to-provider mapping lives only in the catalog.
import chat from "./chat.js";
import customCommand from "./custom_command.js";
import issueSummary from "./issue_summary.js";
import issueReply from "./issue_reply.js";
import subIssues from "./sub_issues.js";
import assigneeSuggestion from "./assignee_suggestion.js";
import issueCompletion from "./issue_completion.js";
import typoCheck from "./typo_check.js";
import wikiSummary from "./wiki_summary.js";
import wikiCompletion from "./wiki_completion.js";
import stuffTodo from "./stuff_todo.js";
import healthReport from "./health_report.js";
import healthReportComparison from "./health_report_comparison.js";

/** @type {Record<string, (fixtures: object) => Promise<void>>} */
export const SCENARIOS = {
  "chat": chat,
  "custom-command": customCommand,
  "issue-summary": issueSummary,
  "issue-reply": issueReply,
  "sub-issues": subIssues,
  "assignee-suggestion": assigneeSuggestion,
  "issue-completion": issueCompletion,
  "typo-check": typoCheck,
  "wiki-summary": wikiSummary,
  "wiki-completion": wikiCompletion,
  "stuff-todo": stuffTodo,
  "health-report": healthReport,
  "health-report-comparison": healthReportComparison,
};
