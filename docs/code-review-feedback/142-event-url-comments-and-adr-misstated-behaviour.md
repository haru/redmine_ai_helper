# CRF-142: Comment, description and ADR misstated how event_url and the returned path behave

**Date**: 2026-12-10
**Source**: Local AI review (speckit-review-run)
**Feature**: branch `097-fix-activity-event-url`
**Files**: lib/redmine_ai_helper/tools/project_tools.rb, docs/adr/082-activity-event-url-relative-path.md
**Category**: doc-comment
**Related**: CRF-032, CRF-134

## Feedback

The comment said calling `event_url` without arguments protects a Proc returning a String, but Procs and Symbols call `.merge` either way. The tool description said the path is relative to the Redmine root, although it includes the sub-URI prefix. The ADR said the path holds only IDs and identifiers (it also holds wiki titles, filenames and revisions) and did not name the chat and MCP handlers.

## Original Code

```ruby
# Called without arguments: an event_url defined as a String does not accept options.
```

## Fix

Comment, description, YARD, ADR-082, research and contract were corrected. A test now sets a sub-URI and asserts the prefixed path.

## Root Cause

The comment was written from research.md R-002, which reasoned about the one call form rejected and did not check the chosen one against the same input. The wording "relative to the Redmine root" ignored R-003, which had measured the prefix.

## Prevention

For every "X would fail" reason, check that the chosen alternative does not fail on the same input. Check a path or URL description against a sub-URI deployment before writing it into a tool description.

**Promoted to**: Not yet
