# CRF-167: E2E docs and comments claimed more isolation and coverage than the code gives

**Date**: 2026-12-16
**Source**: Local AI review (speckit-review-run: comments, simplify)
**Feature**: branch `feature/105-playwright-e2e-tests`
**Files**: docs/e2e_testing.md, docs/adr/087-e2e-redmine-isolation.md, e2e/server/e2e_boot.rb, e2e/server/seed.rb, e2e/lib/secret_scan.js, .devcontainer/.env.example
**Category**: doc-comment
**Related**: CRF-163, CRF-011, CRF-129

## Feedback

Docs said the run writes nothing outside `e2e/.run/` although `config/ai_helper/config.yml` (plugin logger, Langfuse) is still read; a guard in `e2e_boot.rb` that cannot fail was documented with a nonexistent `+path+`; comments cited the wrong FR, said the DB is scanned though it is excluded, and omitted `failed`/`#errorExplanation`; `.env.example` used non-empty placeholder keys that count as set.

## Original Code

```
writes nothing outside `e2e/.run/`
# Raise unless +path+ lies inside e2e/.run/.
export E2E_OPEN_AI_KEY=XXXXXXXX
```

## Fix

Scope stated with its condition (no `logger:` section, no Langfuse); the dead guard removed; comments corrected; placeholders emptied.

## Root Cause

"Never/nothing" claims were written from the design intent without listing the other paths that read or write the same resource (CRF-163), and comments were not re-read after the code changed.

## Prevention

Before writing "nothing"/"never" about files or network, list every config the process still reads and name the claim's condition. A guard comment names the input it checks; a guard that cannot fail is removed, not documented.

**Promoted to**: Not yet
