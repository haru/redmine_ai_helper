# SF-061: Did not specify how the report prompts treat metrics that are now omitted

**Date**: 2026-12-12
**Feature**: specs/102-fix-issue-data-visibility (branch `bugfix/102-fix-issue-data-visibility`)
**Artifact**: spec.md
**Category**: scope-gap
**Related**: SF-019

## Feedback

A code review pointed out that `get_metrics` now leaves out repository and spent-time figures for some viewers, while the health report prompts always ask for a repository section and cover only "no repository", "access error" and "zero commits". The LLM could write that the project has no repository.

## What the AI Wrote

> 持たない場合は指標そのものを除き、0 として扱わない(FR-007 と同じ理由)。(FR-017)

## Correction

FR-022 requires the report prompts (Japanese and English) to omit the repository section and the spent-time figures when they are absent and not to say there is no repository or no time. A clarification records the choice.

## Root Cause

The spec defined the data side (omit the keys) and did not follow the data to its consumer, the prompt templates, which assume the keys exist or the repository is missing for one of three known reasons. The consumers were not listed when the requirement was written.

## Prevention

When a requirement removes a key from data that an LLM prompt consumes, list the prompts and templates that read it (grep `assets/prompt_templates/`) and state in the spec what each should do when the key is absent.

**Promoted to**: Not yet
