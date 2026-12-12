# CRF-157: ADR-085, research, YARD and wiki text diverged from the code and from research.md

**Date**: 2026-12-12
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `bugfix/102-fix-issue-data-visibility`
**Files**: docs/adr/085-ai-helper-data-follows-redmine-field-visibility.md, specs/102-fix-issue-data-visibility/research.md, lib/redmine_ai_helper/tools/project_tools.rb, lib/redmine_ai_helper/project_metrics_calculator.rb, app/views/ai_helper/issues/_similar_issues.html.erb, db/migrate/20261212000001_delete_issue_summary_caches.rb, wiki/pages/health-report.md, wiki/pages/issue-ai-features.md
**Category**: doc-comment
**Related**: CRF-032, CRF-092

## Feedback

The ADR omitted why `Issue.visible` is in the decision, listed an alternative that research does not contain and gave a reason different from R-005, and said `User.current` is read once and that keys are removed for revisions, which the code does not do. The `get_metrics` `@return`, the journal-count comment, the "behavior is unchanged" class comment, an ERB comment about a missing key, the migration's "regenerated" and two wiki sentences described behaviour the code does not have.

## Original Code

Examples: "the keys are removed" for revisions; "(other users' private notes are not counted)"; "so they are regenerated with the fixed builder".

## Fix

Rewrote each statement from the code, added the zero/`nil` alternative to research R-003, aligned the R-005 reason, and corrected the wiki sentences. Not yet committed at the time of recording.

## Root Cause

The ADR and comments were written from the plan's decisions rather than from a re-read of the finished code, and the "alternatives" and "read once" claims were not checked against research.md and the call sites (CRF-032 rule not applied).

## Prevention

After the last code change, re-read every comment, YARD block, ADR sentence and wiki sentence that mentions the changed behaviour and check each claim against the code (a grep of the key or method name), and every ADR alternative against its R-NNN section.

**Promoted to**: Not yet
