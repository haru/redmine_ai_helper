# SF-067: Wrong task cross-reference and Playwright paths written without checking how they resolve

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: tasks.md (T010, T014)
**Category**: unconfirmed-assumption
**Related**: SF-040

## Feedback

After `/speckit-analyze`, the user asked for the findings to be fixed: T014 pointed `globalTeardown` at T019 (a verification task) while the file is created in T047, and paths in T010/T014 would not resolve from where the tool runs.

## What the AI Wrote

> `testDir: "e2e"` ... `webServer { command: "e2e/server/start.sh", ...` ... `globalTeardown` (T019)

and in T010: `exec bundle exec puma -b tcp://127.0.0.1:4000 e2e/server/config.ru` "from `/usr/local/redmine`".

## Correction

`testDir: "."` (config-relative), `webServer.command: "bash e2e/server/start.sh"` with `cwd` set to the plugin root, an absolute `config.ru` path in T010, and `globalTeardown: "./global-teardown.js"` created as a no-op in T014 and filled in T047.

## Root Cause

The AI wrote the paths as seen from the plugin root, while the config file lives in `e2e/` and Playwright resolves `testDir` and the `webServer` cwd relative to the config file; it did not look up that rule. The task number was written before tasks were renumbered and was not re-checked against the final list.

## Prevention

When a task prescribes a path or working directory for a tool option, state which directory the tool resolves it against (from the tool's documentation) and use that; after writing tasks.md, grep every `T0NN` reference and confirm it names the task that does the thing described.

**Promoted to**: Not yet
