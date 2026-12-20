# SF-071: Same-cause grep for the link instruction stopped at the shared prompts

**Date**: 2026-12-16
**Feature**: specs/104-fix-subdirectory-urls (branch `bugfix/104-fix-subdirectory-urls`)
**Artifact**: spec.md (FR-009, FR-010), research.md (R-005, R-006), contracts/prompt-root-path.md
**Category**: scope-gap
**Related**: SF-070, SF-003, SF-015

## Feedback

A local AI review found that the instruction FR-009 names as the cause ("write
Redmine links as paths starting with `/`") also appears in the backstories of two
agents: `wiki_agent/backstory` and `version_agent/backstory` (en and ja). They were in
neither the spec nor the research. The user answered "fix everything; correct the spec
where needed", so the four places are now in scope.

## What the AI Wrote

- FR-009: "The prompts hold two instructions for how the LLM writes links to Redmine
  … `leader_agent/system_prompt` … `base_agent/system_prompt` …".
- R-006 and `contracts/prompt-root-path.md`: only the four shared templates
  (`base_agent/system_prompt{,_ja}`, `leader_agent/system_prompt{,_ja}`) take
  `root_path`.

## Correction

- spec.md: FR-009 lists a third group (the two backstories, en and ja); FR-010 requires
  the same `root_path` fix and an unchanged text on a root deployment; two Clarifications
  entries record the decision.
- research.md R-005: the grep command and a table of every hit with its decision;
  R-006: how the backstories get `root_path` (`BaseAgent#root_path`).
- contracts/prompt-root-path.md: four more template rows and two more callers.
- research-fr009-results.md: a note that the backstory change is verified by rendering,
  not by a live LLM run.

## Root Cause

The AI found the link instruction by reading the two prompts that the chat uses, and
wrote FR-009 around them. AGENTS.md already says to grep a repeated pattern and list
every hit (SF-070), but the AI applied that to JavaScript only. It did not grep the
prompt templates for the instruction's own wording, so the agent-specific backstories,
which repeat it, were not seen until review.

## Prevention

When a spec names a prompt instruction as the cause, grep `assets/prompt_templates/`
for that instruction in every language the templates exist in (en and ja), and list
every hit in the spec as in or out of scope. A grep for the cause covers all file types
that can hold it (JavaScript, ERB, Ruby, YAML templates), not only the type of the
reported symptom.

**Promoted to**: Not yet
