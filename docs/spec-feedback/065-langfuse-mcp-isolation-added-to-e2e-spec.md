# SF-065: Added Langfuse and MCP isolation to the E2E spec from a general "do not affect the dev environment" constraint

**Date**: 2026-12-16
**Feature**: specs/105-playwright-e2e-tests (branch `feature/105-playwright-e2e-tests`)
**Artifact**: spec.md
**Category**: scope-creep
**Related**: SF-002, SF-039

## Feedback

Asked whether to keep the AI-added requirement, the user answered: "Connection checks for Langfuse, Qdrant and MCP servers are not needed. They will be handled in a separate backlog."

## What the AI Wrote

> **FR-006**: E2E runs must not use the developer's local Langfuse settings or external MCP server settings.

plus an edge case: "Even if the developer has Langfuse or external MCP settings locally, the E2E run does not send to or connect to them."

The request's isolation constraint named only the database (a dedicated SQLite file created fresh each run) and the port (4000).

## Correction

FR-006 and the edge case were removed. The Assumptions section now states that Langfuse, Qdrant (vector search) and external MCP server connections are out of scope for this feature and handled in a separate backlog; features that need vector search are excluded.

## Root Cause

The AI extended the request's heading "do not affect the existing development environment" to every external service the Redmine process could reach, and wrote that extension as a functional requirement. The concrete items under the heading (DB, port) bounded what the user meant, but the AI treated them as examples. It did flag the requirement as AI-added in the clarification question, which is how it was caught, but it should not have been written as an FR before the user agreed. It also did not check that `config/ai_helper/` does not exist in this environment, which made the requirement moot here.

## Prevention

When a request gives a general constraint followed by concrete items, write requirements only for the listed items; any further item the AI infers from the general constraint goes into the clarification questions (not into an FR) until the user confirms it.

**Promoted to**: Not yet
