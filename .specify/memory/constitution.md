<!--
SYNC IMPACT REPORT
=================
Version change: 1.4.1 → 1.5.0
Modified principles:
  - I. Test-First Development: added the Playwright E2E requirement for
      features that change what a user sees or does in the browser.
Added sections: N/A
Removed sections: N/A
Modified sections:
  - Development Workflow: new step 8 (run the affected E2E scenarios);
      later steps renumbered.
  - Code Standards: new "E2E testing" row.
Templates requiring updates:
  - .specify/templates/plan-template.md  ✅ No change needed (Constitution Check
      reads this file at runtime).
  - .specify/templates/spec-template.md  ✅ No change needed.
  - .specify/templates/tasks-template.md ✅ No change needed.
Deferred TODOs: None.
-->

# Redmine AI Helper Plugin Constitution

## Core Principles

### I. Test-First Development (NON-NEGOTIABLE)

Test-Driven Development is mandatory without exception. The workflow MUST follow
Red → Green → Refactor in strict order:

- Tests MUST be written and confirmed failing before any implementation begins.
- Use `shoulda` (context/should blocks) for all test assertions — never rspec.
- Use `mocha` only for mocking external services (e.g., LLM APIs, Qdrant).
- Test coverage MUST reach 95% or higher (verified via `coverage/` directory).
- Test files MUST be located in `test/unit/` (models, agents, tools),
  `test/functional/` (controllers), or `test/integration/` (API-level tests).
- Use `test/model_factory.rb` for test fixtures; avoid raw ActiveRecord creation.
- A feature that adds or changes an AI feature a user operates in the browser
  (chat, issue/wiki/health-report screens, model profile settings, and the like)
  MUST add or update its Playwright E2E scenario under `e2e/` in the same
  change, and MUST run the affected scenarios (`E2E_FEATURE=<n>`, at least one
  provider) before review. The E2E suite is local-only: it calls real LLM APIs,
  so it is not part of `npm test`, the coverage figure or
  `.devcontainer/regression-check.sh` (see `docs/e2e_testing.md`, ADR-087).
  When no provider API key is available, the author MUST say so in the PR
  instead of skipping silently.

**Rationale**: Untested code is a liability in a plugin that interacts with
external AI APIs and modifies Redmine core behaviour. High coverage ensures
regressions surface before they reach production. Unit tests mock the LLM, so
only a real-browser, real-LLM run proves that a screen and its provider
settings work end to end.

### II. Design Document Authority (NON-NEGOTIABLE)

Specifications in the `specs/` directory are AUTHORITATIVE and MANDATORY.

- Implementations MUST follow design documents exactly: architecture, file
  paths, method placement, public APIs, and test locations.
- Deviations from a design document MUST NOT be made without explicit user
  approval obtained before implementation begins.
- When a design appears incorrect, the agent MUST ask the user first rather
  than silently implementing a different approach.
- `AGENTS.md` is a secondary authority for runtime development guidance and
  MUST be respected in the absence of a `specs/` document.

**Rationale**: Design authority prevents drift between intent and
implementation, especially in a multi-agent workflow where assumptions compound.

### III. Simplicity (KISS, DRY, YAGNI)

Only implement what is directly requested or demonstrably necessary. Prefer
straightforward solutions over clever ones.

**KISS — Keep It Simple, Stupid**:
- MUST NOT add complexity beyond what the task requires.
- Straightforward, readable code is preferred over clever abstractions.
- If a solution can be expressed in fewer, simpler lines without sacrificing
  correctness, it MUST be preferred.

**DRY — Don't Repeat Yourself**:
- MUST NOT duplicate logic across the codebase; extract shared behaviour into
  methods, modules, or concerns when the same pattern appears three or more
  times.
- MUST NOT create premature abstractions for two similar lines — three similar
  occurrences justify extraction.

**YAGNI — You Aren't Gonna Need It**:
- MUST NOT add features, refactor surrounding code, or make "improvements"
  beyond the stated task scope.
- MUST NOT implement fallback error handling — errors MUST surface immediately
  for proper diagnosis. Silent fallbacks are forbidden.
- MUST NOT add backwards-compatibility shims, re-exports, or deprecation
  stubs for removed code — delete cleanly.
- MUST NOT design for hypothetical future requirements.
- Complexity beyond the minimum MUST be justified in the Complexity Tracking
  table of `plan.md`.

**Rationale**: Over-engineering obscures real behaviour and creates maintenance
debt in a codebase that must remain understandable for Redmine administrators.

### IV. Redmine Plugin Conventions

All code MUST integrate with Redmine's architecture and design system.

- **Ruby**: Follow Ruby on Rails conventions; write comments in English; use
  `ai_helper_logger` for logging — never `Rails.logger`.
- **JavaScript**: Use `let`/`const` (no `var`); vanilla JavaScript only
  (no jQuery); write comments in English.
- **CSS**: Use Redmine's class definitions exclusively; no custom colors or
  fonts; use `.box` for container elements.
- **Frontend security**: Build HTML in ERB templates, not JavaScript; JavaScript
  MUST only manipulate DOM elements already rendered by ERB.
- **Icons/i18n**: Use `sprite_icon` for icons; use `t()`/`l()` for
  internationalized text in templates.
- **Agents**: Inherit from `RedmineAiHelper::BaseAgent`; registration is
  automatic via the `inherited` hook — no manual registration.
- **Tools**: Defined via `RedmineAiHelper::BaseTools` DSL; override
  `available_tool_providers` to expose them to an agent.

**Rationale**: Redmine has its own conventions and design system. Violating
them produces UI inconsistency and upgrade incompatibility.

### V. Security-First Development

Security vulnerabilities MUST be treated as blocking defects.

- MUST NOT introduce XSS, SQL injection, command injection, or other OWASP
  Top 10 vulnerabilities.
- Disk file paths MUST NEVER be embedded in JSON text sent to LLMs; they MUST
  only be passed via RubyLLM's `with:` parameter or dedicated image tool
  parameters.
- Validate inputs at system boundaries (user input, external API responses);
  trust internal framework guarantees.
- If a security issue is discovered during implementation, STOP and fix it
  immediately before continuing.

**Rationale**: The plugin handles user-supplied content and passes data to
external AI services. A security failure could expose Redmine project data or
allow privilege escalation.

### VI. Documentation & Architecture Decision Records

Project documentation MUST be maintained proactively and consistently.

**Documentation directory (`docs/`)**:
- Agents MUST reference existing documentation in `docs/` when relevant.
  Document content MUST be inferred from filenames before reading.
- New documentation files MUST have descriptive, self-explanatory filenames
  that clearly convey the topic (e.g.,
  `mcp_transport_configuration_examples.md`, not `notes.md`).
- All documentation under `docs/` MUST be written in English.

**Architecture Decision Records (`docs/adr/`)**:
- ADRs MUST be written in `docs/adr/` for every significant design decision.
- ADRs are append-only; existing records MUST NEVER be modified. Reversals
  or supersessions MUST be recorded as new ADRs referencing the prior one.
- If an agent is uncertain whether a decision warrants an ADR, it MUST ask
  the user before proceeding.
- ADRs MUST follow the standard format: title, context, decision, status,
  and consequences.

**Review Feedback Logs (`docs/spec-feedback/`, `docs/code-review-feedback/`)**:
- After applying a user-requested correction to a specification (`specs/`
  artifacts such as `spec.md`, `plan.md`, `tasks.md`, or a design document),
  agents MUST record it in `docs/spec-feedback/` using the
  `record-spec-feedback` skill.
- After changing code in response to a review finding (GitHub Copilot PR
  review or a local AI review), agents MUST record it in
  `docs/code-review-feedback/` using the `record-code-review-feedback` skill.
- Typo-only or wording-only fixes and review findings that were not adopted
  MUST NOT be recorded.
- Each entry MUST state the feedback, the root cause (why the AI produced the
  original output), and a concrete prevention rule.
- Logs are append-only (except for updating an entry's "Promoted to" field
  when its prevention rule is promoted) and written in English, following the
  template in each directory's `README.md`.
- Before writing or updating a specification (`/speckit-specify`,
  `/speckit-clarify`, `/speckit-plan`), agents MUST read the index in
  `docs/spec-feedback/README.md` and the entries relevant to the feature.
- Before writing or changing code, including tests (`/speckit-implement` or
  any other code change), agents MUST read the index in
  `docs/code-review-feedback/README.md` and the entries relevant to the files
  or area being changed.

**Rationale**: ADRs preserve the reasoning behind architectural choices for
future maintainers. An append-only policy ensures decision history is never
lost or rewritten. English documentation ensures accessibility across the
open-source contributor base. Review feedback logs turn repeated corrections
into reusable knowledge so the same mistakes are not made again.

## Development Workflow

All feature work MUST follow this sequence:

1. Branch from `develop` using git-flow (`feature/`, `fix/`, etc.).
2. Read the relevant entries in `docs/spec-feedback/`, then create or update
   the specification in `specs/<###-feature-name>/spec.md`. Record every
   user-requested correction in `docs/spec-feedback/` (see Principle VI).
3. Read the relevant entries in `docs/code-review-feedback/`, then write
   failing tests (Red phase) — get user confirmation before proceeding.
4. Implement minimum code to pass tests (Green phase).
5. Refactor while keeping tests green (Refactor phase).
6. Run `rubocop` after every Ruby file modification and fix all offenses before
   proceeding. Zero offenses is the required gate. Use the `/rubocop` skill for
   the full fix-and-verify workflow.
7. Verify test coverage is 95%+ before requesting review.
8. For a feature that changes a browser-operated AI feature, add or update the
   Playwright E2E scenario and run the affected scenarios (see Principle I).
9. Run `yard stats --list-undoc` and fix ALL undocumented public APIs before
   requesting review. Zero undocumented items is the required gate.
10. Record every review finding that leads to a code change (GitHub Copilot PR
   review or local AI review) in `docs/code-review-feedback/` (see Principle VI).
11. Merge via PR targeting `develop`; `main` receives only production-ready releases.

**Commit messages** MUST be written in plain English. MUST NOT reference
Claude Code or any AI tooling in commit messages.

Design documents in `specs/` MUST be created or updated before implementation
begins for any non-trivial feature (see Principle II).

ADR records in `docs/adr/` MUST be created when significant design decisions
are made during planning or implementation (see Principle VI).

## Code Standards

| Area | Requirement |
|------|-------------|
| Ruby style | Rails conventions; English comments; `ai_helper_logger` only |
| JS style | `let`/`const`; no `var`; vanilla JS; English comments |
| CSS | Redmine design system only; no custom colors or fonts |
| Testing framework | `shoulda` assertions; `mocha` for external mocks |
| Coverage target | ≥ 95% (checked in `coverage/`) |
| E2E testing | Playwright under `e2e/`; local-only, real LLM calls; required for browser-operated AI feature changes; not in regression-check |
| Code linting | Run `rubocop` after every Ruby file modification; zero offenses required; use `/rubocop` skill for auto-fix and test verification |
| Documentation | YARD for all public APIs; MUST run `yard stats --list-undoc` after implementation and fix all undocumented items before PR review |
| File creation | Prefer editing existing files; create new files only when necessary |
| Error handling | Surface errors immediately; NEVER add silent fallbacks |
| ADR | Write in `docs/adr/` for significant design decisions; append-only |
| docs/ files | Descriptive English filenames; all content in English |
| Review feedback | Read `docs/spec-feedback/` before specs and `docs/code-review-feedback/` before code; record spec corrections and adopted review findings there; append-only |

## Governance

This constitution supersedes all other practices and policies in this
repository. Where a conflict exists between this document and any other guide,
this document takes precedence.

**Amendment procedure**:
1. Propose the amendment with rationale in a PR description or design doc.
2. Obtain explicit user/maintainer approval before merging.
3. Provide a migration plan for any principle change that affects existing code.
4. Increment `CONSTITUTION_VERSION` following semantic versioning:
   - MAJOR: Backward-incompatible principle removal or redefinition.
   - MINOR: New principle or materially expanded guidance.
   - PATCH: Clarification, wording, or non-semantic refinements.
5. Update `LAST_AMENDED_DATE` to the date of the change (ISO 8601).

**Compliance review**: Every PR MUST include a Constitution Check that verifies
the implementation does not violate any principle. The Constitution Check
section in `plan.md` serves this purpose for planned features.

For runtime development guidance not covered by this constitution, refer to
`AGENTS.md`.

**Version**: 1.5.0 | **Ratified**: 2026-02-27 | **Last Amended**: 2026-12-16
