# CRF-171: Two agent backstories still told the LLM to start links with "/"

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run, parallel)
**Feature**: branch `bugfix/104-fix-subdirectory-urls`
**Files**: assets/prompt_templates/wiki_agent/backstory{,_ja}.yml, assets/prompt_templates/version_agent/backstory{,_ja}.yml, lib/redmine_ai_helper/base_agent.rb, lib/redmine_ai_helper/agents/wiki_agent.rb, lib/redmine_ai_helper/agents/version_agent.rb
**Category**: edge-case
**Related**: CRF-005

## Feedback

The fix passed `root_path` into the shared and leader prompts, but the WikiAgent and VersionAgent backstories repeat the instruction ("The URL should start with \"/\"", "a relative path starting with `/`"). Under a subdirectory the model could still write an unprefixed path from those agents.

## Fix

Both backstories (en and ja) take `root_path`; `BaseAgent#root_path` returns `Rails.application.routes.url_helpers.home_path` and is used by `system_prompt` and the two backstories. Tests assert the prefixed text under `/redmine` and the old text on a root deployment. See SF-071.

## Root Cause

The fix searched for the prompt that the chat verification pointed at and did not grep the templates for the instruction's wording.

## Prevention

When a prompt text is changed because it names a path or format, grep all of `assets/prompt_templates/` (en and ja) for the same wording and update or list every hit.

**Promoted to**: Not yet
