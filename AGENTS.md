# Repository Guidelines

## Project Overview
Redmine AI Helper Plugin — a Ruby on Rails plugin that adds AI-powered chat to Redmine. Uses a multi-agent architecture backed by RubyLLM for LLM interactions.

## Build, Test, and Development Commands
All `bundle` commands run from the **Redmine root** (`/usr/local/redmine`), not the plugin directory.

```bash
# Install gems
bundle install

# Prep test DB (run in order; setup_scm needs migrations applied first)
bundle exec rake redmine:plugins:migrate RAILS_ENV=test
bundle exec rake redmine:plugins:ai_helper:setup_scm

# Run full plugin test suite (outputs coverage to coverage/)
bundle exec rake redmine:plugins:test NAME=redmine_ai_helper

# Run a single test file
bundle exec ruby -I"lib:test" plugins/redmine_ai_helper/test/unit/base_agent_test.rb

# Run tests matching a pattern
bundle exec rake redmine:plugins:test NAME=redmine_ai_helper TESTOPTS="--name=/test_name_pattern/"

# RuboCop (must use --ignore-parent-exclusion to avoid Redmine root's config)
rubocop --ignore-parent-exclusion

# Regression check (JS lint → JS tests+coverage → YARD 100% → RuboCop → full test suite)
.devcontainer/regression-check.sh

# YARD doc coverage
yard stats --list-undoc

# Vector maintenance (production only)
bundle exec rake redmine:plugins:ai_helper:vector:generate
bundle exec rake redmine:plugins:ai_helper:vector:regist
bundle exec rake redmine:plugins:ai_helper:vector:destroy
```

JavaScript commands run from the **plugin directory**
(`plugins/redmine_ai_helper`), and require Node.js >= 22 (`npm ci` once to
install):

```bash
npm run lint           # ESLint over assets/javascripts/ and test/javascript/
npm run lint:fix       # Auto-fix what ESLint can fix
npm test               # Vitest (jsdom, no browser/network)
npm run test:coverage  # Vitest + coverage threshold gate
```

The coverage threshold (`vitest.config.js`'s `coverage.thresholds.lines`) is
a ratchet: it only ever increases, tracked toward 90%. See
[docs/javascript_quality_tooling.md](docs/javascript_quality_tooling.md) and
[ADR-023](docs/adr/023-javascript-coverage-ratchet-policy.md).

Playwright E2E tests (local only, real LLM API calls, see
[docs/e2e_testing.md](docs/e2e_testing.md) and ADR-087) run from the **plugin
directory** and are not part of `npm test`, `npm run lint` or the regression
check:

```bash
npm run e2e                  # harness tests, then the selected provider x feature scenarios
npm run e2e:harness          # unit tests of e2e/lib/* only (no server, no LLM)
npm run e2e:harness:ruby     # Ruby test of the LLM call recorder (no server, no LLM)
npm run e2e:lint             # ESLint over e2e/ (npm run lint ignores e2e/)
E2E_PROVIDER=openai E2E_FEATURE=4 npm run e2e   # run one scenario while developing
```

## Specification & Design Reference
- **Design docs in `specs/` are AUTHORITATIVE and MANDATORY** — never deviate without explicit user approval
- For existing feature specifications and architectural decisions, consult `wiki/INDEX.md`
- Before a spec states how existing code or an external API behaves (timing, status/error codes, idempotency), read that code or the official docs in the same step and cite it; write "not documented" when the docs are silent, and never design an ignored-error rule around an undocumented response (SF-008, SF-009)
- When a bug's cause is in a shared code path, grep every caller of that path in the same step and check each one for the same defect; never write a caller as "must not change" until it is confirmed unaffected — include affected callers or ask the user about scope (SF-003, SF-007, SF-015); when the spec names a cause that is a repeated pattern in separate code rather than one shared path (e.g. reading `location.pathname` to find the project), grep for that pattern too and list every hit in the spec as in or out of scope (SF-070)
- When a change adds an exception to a shared code path, read how each caller up to the entry point handles it; a `rescue StandardError` / `rescue => e` around the call counts as affected (CRF-069, SF-029)
- Before a spec says an element or UI state (table striping, a disabled/selected/error state, etc.) looks "like Redmine's existing X", grep Redmine's stylesheets for that element or state and name the selector in the spec; when none exists, ask the user instead of writing it as a requirement (SF-017, SF-018). When a clarification answer rejects a proposed behaviour, do not add a different behaviour the user did not choose without confirming it (SF-018); when writing a chosen option into the spec, do not extend it to override a permission or validation the option did not mention (SF-039)
- When a spec cites a Redmine screen as the standard for a permission check, grep Redmine's app/ for every view (HTML and API) and controller that renders the same value, name the check each uses, and ask the user when they differ (SF-059)
- When a spec leaves a user-visible presentation choice open (chart form, layout, loading/streaming display, state wording), ask the user with options instead of settling it in plan/research on implementation-cost grounds; YAGNI applies only to choices the user cannot see (SF-019, SF-020)
- A rule declared as implemented in two languages (a comment "kept identical to", an ADR naming both) is changed and tested in both in the same change, and new cases go into the shared contract table first (CRF-051, CRF-053, CRF-060)

## Architecture Overview

### Request Flow
```
Controller (AiHelperController)
  → RedmineAiHelper::Llm          # Entry point from controllers, creates Langfuse trace
    → LeaderAgent#perform_user_request  # Generates goal, steps, coordinates agents
      → BaseAgent#chat             # Direct RubyLLM.chat (no tools)
      → BaseAgent#assistant        # AssistantProvider → RubyLLM::Chat with tools
        → LlmProvider.get_llm_provider  # Returns OpenAI/Anthropic/Gemini/Azure/Compatible
          → Provider#create_chat   # Configures and returns RubyLLM::Chat instance
```

- **Agent registration**: All agents auto-register via `inherited` hook; inherit from `BaseAgent`
- **Tool system**: `BaseTools` DSL (`define_function`/`property`) generates `RubyLLM::Tool` subclasses. `BaseAgent#available_tool_providers` returns the tool classes to use.
- **Read-only mode**: `BaseTools.define_function` accepts `write: true`. Write tools are dropped when `AiHelperSetting.read_only_mode?`. External MCP sub-agents are disabled wholesale. See ADR-005 and ADR-015.
- **LLM providers**: OpenAI, Anthropic, Gemini, Azure OpenAI, OpenAI-compatible (`lib/redmine_ai_helper/llm_client/`); each provider subclass implements `configure_ruby_llm` (sets API keys) and optionally overrides `create_chat`
- **Streaming**: `AiHelper::Streaming` concern provides SSE streaming via `stream_llm_response`; agents accept a `stream_proc` callback for incremental content delivery
- **Langfuse observability**: `LangfuseWrapper` manages traces and spans at the orchestration level (`Llm` class); `BaseAgent#setup_langfuse_callbacks` registers `after_message` callbacks on `RubyLLM::Chat` instances to create Langfuse generations with token usage
- **Custom commands**: Users define reusable commands (global/project/user scoped) stored in `AiHelperCustomCommand`. `CustomCommandExpander` expands `/command_name input` syntax with template variables (`{input}`, `{user_name}`, `{project_name}`, `{datetime}`)
- **Image/multi-modal attachments**: Images attached to Issues, Wiki pages, and Board messages are sent to LLMs for visual understanding. `IssueTools`/`WikiTools`/`BoardTools` use `AttachmentImageHelper` to collect image paths; images are provided to the LLM via `BaseAgent#chat(with:)` or dedicated image tool parameters — disk paths are never embedded in the textual prompt/JSON sent to the LLM. Image detection uses Redmine's `Attachment#image?` (bmp, gif, jpg, jpe, jpeg, png, webp)

Key agents: `IssueReadAgent`, `IssueWriteAgent`, `RepositoryAgent`, `WikiAgent`, `ProjectAgent`, `BoardAgent`, `SystemAgent`, `UserAgent`, `VersionAgent`, `DocumentationAgent`, `FileAgent`, `LeaderAgent`, `McpAgent`, `WebSearchAgent`

### Tool System DSL Example
```ruby
class MyTools < RedmineAiHelper::BaseTools
  define_function :do_something, description: "Does something" do
    property :input, type: "string", description: "The input", required: true
  end

  def do_something(input:)
    # implementation
  end
end
```
Agents expose tools by overriding `available_tool_providers` to return an array of `BaseTools` subclasses (e.g. `[MyTools]`). The base `available_tool_classes` method calls `available_tool_providers` and expands each provider via `.tool_classes`, returning a flat array of `RubyLLM::Tool` subclasses passed to `RubyLLM::Chat#with_tools`.

## Data Models
- `AiHelperConversation` / `AiHelperMessage` — Chat conversation storage
- `AiHelperSummaryCache` — Cached summaries to avoid re-computation
- `AiHelperSetting` / `AiHelperProjectSetting` — Global and project-level settings
- `AiHelperModelProfile` — LLM provider configurations
- `AiHelperVectorData` — Vector embeddings for issue/wiki similarity search (Qdrant)
- `AiHelperCustomCommand` — User-defined reusable prompt commands

## Key Components
- `lib/redmine_ai_helper/llm.rb` — Entry point from controllers, wraps all agent calls with Langfuse traces
- `lib/redmine_ai_helper/base_agent.rb` — Agent base class: `chat` (with `with:` for images), `assistant`, `perform_task`, `setup_langfuse_callbacks`
- `lib/redmine_ai_helper/base_tools.rb` — Tool DSL: `define_function`/`property`/`item` → `RubyLLM::Tool` generation
- `lib/redmine_ai_helper/assistant.rb` — Wraps `RubyLLM::Chat` with unified interface (`add_message`, `run`, `messages`)
- `lib/redmine_ai_helper/assistant_provider.rb` — Factory: creates Assistant from LLM provider + instructions + tools
- `lib/redmine_ai_helper/util/attachment_image_helper.rb` — Extracts image attachment disk paths from containers (Issue, WikiPage, Message)
- `app/controllers/ai_helper_controller.rb` — Main controller with streaming support
- `assets/prompt_templates/` — Internationalized YAML prompt templates (EN/JP)
- `config/ai_helper/config.json` — MCP server configuration
- `config/ai_helper/config.yml` — Langfuse configuration

## Custom Agent Development
1. Inherit from `RedmineAiHelper::BaseAgent` — automatic registration via `inherited` hook
2. Create tools inheriting from `RedmineAiHelper::BaseTools`
3. Override `available_tool_providers` to return an array of your `BaseTools` subclasses (e.g. `[YourTools]`)
4. Override `backstory` to return the agent's system prompt context
5. See `example/redmine_fortune/` for a complete example

## Coding Conventions

### Ruby
- Follow Ruby on Rails conventions
- `# frozen_string_literal: true` at file top
- Double quotes for string literals (enforced by RuboCop)
- Write comments in English
- Logging: mixin `RedmineAiHelper::Logger`, use `ai_helper_logger` — **never** `Rails.logger`
- Error handling: **NEVER implement fallback error handling**. Let errors surface immediately. No silent continues.
- A `rescue` that turns failures into a result value (a "failed" flag, an error response) lists the error classes the external call can raise (API, network, parse) — never `StandardError` — and wraps only that call. Specs and contracts that prescribe such a rescue name the classes too. A value returned across an adapter or plugin boundary is checked with `is_a?` where it is first used, and a violation raises. A log line for a failed operation on a created resource names that resource's id (CRF-014, CRF-022, SF-010) The class list is taken from the library's source: grep the call's request and response code for every `raise` and check each class's ancestors, including malformed responses (SF-063).
- A method that returns a union is consumed with `case`/`when` over every member and an `else` that raises. Data read back from the database or a file is boundary input: validate its element types (CRF-050)
- A teardown that releases several independent resources runs every release even when an earlier one throws, collects the errors and rethrows them after the last release (`AggregateError` for more than one); its test makes one release throw and asserts every other resource was released (CRF-110)
- Value objects validate their documented invariants in `initialize` and raise `ArgumentError`. A method documented to accept a type union branches on the types explicitly and raises on anything else — do not let `to_s` or `&.` absorb unexpected values (CRF-003, CRF-009)

### Testing
- **TDD**: Write tests before implementing features
- Assert cross-call properties (e.g. a cache prefix) by equality: build two instances with every per-request input changed and `assert_equal` the stable part. For a value that crosses layers (agent → provider → request payload), add at least one test from the top-level entry point to the rendered payload. Every new `raise`/guard branch gets a test that drives it (CRF-006, CRF-010)
- A test helper that parses source (CSS, templates, config) throws on constructs it does not model, with a test for that throw. Every negative assertion covers the equivalent spellings of what it forbids and asserts that the searched region was found (CRF-024, CRF-033)
- For every new guard or branch, run its test once with the guard removed and confirm it fails. When the expected outcome can also come from another layer (framework page breaks, `authorize`), arrange the input so only the guard can produce it (CRF-051)
- A test that checks an element was moved asserts, before running the code, that the element is not already at the target, and places it where the production hook or ERB renders it. A fixture renders an element only for the page types where the ERB renders it (read the `if` around it) and nests it exactly as the ERB does, wrappers included (CRF-042, CRF-077)
- A new permission guard gets a success test that runs as a non-admin holding exactly the required permissions; an administrator passes every `allowed_to?` check, so an admin-only success test cannot catch a wrong permission name or project (CRF-120)
- A guard that joins conditions with `&&` gets one test per condition in which only that condition is false; a mapping table that renames keys gets a test for every renamed entry (CRF-130)
- Before writing role/member setup in a test, grep `test/test_helper.rb` and extend the shared helper with a keyword instead of adding lines after it (CRF-122, CRF-127, CRF-132)
- Before declaring a constant or list in a test, grep the test directory for it; when a second file needs it, define it in `test/test_helper.rb` (CRF-140)
- A shared test helper that changes global state registers its own teardown when included, and raises on inputs outside the types it documents, with a test for each raise (CRF-164)
- Framework: `shoulda` (context/should blocks) + `mocha` (mocking external servers only)
- Test fixtures: `test/model_factory.rb` (FactoryBot)
- Test structure: `test/unit/` (models, agents, tools), `test/unit/lib/` (lib classes), `test/functional/` (controllers), `test/integration/` (API)

### File Structure Patterns
- Controllers: `app/controllers/ai_helper_*.rb`
- Models: `app/models/ai_helper_*.rb`
- Agents: `lib/redmine_ai_helper/agents/*_agent.rb`
- Tools: `lib/redmine_ai_helper/tools/*_tools.rb`

### Frontend
- HTML in ERB templates only — **never build HTML in JavaScript** (XSS prevention)
- JavaScript: vanilla ES6 only (`const`/`let`, classes), no jQuery
- Write comments in English
- CSS: use Redmine's existing classes (`.box`), no custom colors/fonts
- Icons: `sprite_icon` helper; i18n: `t()` / `l()`
- An async continuation that writes into a long-lived element checks ownership with a token captured when the operation starts, on both success and failure, not only `isConnected`. Objects created on DOM addition that have a release API (`destroy`, `disconnect`) are released on removal (CRF-045, CRF-061)

### Configuration
- Global settings: `AiHelperSetting` model
- Project settings: `AiHelperProjectSetting` model
- Model profiles: `AiHelperModelProfile` for LLM configurations
- MCP endpoints: `config/ai_helper/config.json` (STDIO/HTTP via RubyLLM's built-in MCP client)
- Langfuse: `config/ai_helper/config.yml`
- Prompt templates: `assets/prompt_templates/` (English and Japanese)

## Git Workflow
- **git-flow**: `develop` is integration branch, `main` is production — always branch from `develop`
- Branch naming: `feature/NNN-description`, `bugfix/NNN-description`
- Write commit messages in plain English
- Do not include any information about Claude Code in commit messages
- **NEVER commit or push without explicit user permission**
- **NEVER run destructive git commands without an explicit user instruction** — this includes
  `git clean`, `git reset --hard`, `git checkout .` / `git restore .`, `git stash drop|clear`,
  `git branch -D`, `git rebase`, and force pushes. They discard work that git cannot recover,
  including untracked files that are not in any commit.
- To undo your own changes, delete or revert **only the specific files you touched**, named
  explicitly. Never use a whole-tree sweep to "tidy up" — the working tree may hold untracked
  files (local tooling directories, caches, scratch work) that belong to the user, not to you.
- Before removing anything, inspect what will be removed (e.g. `git clean -nd`) and confirm with
  the user.

## Documentation & ADRs
- Technical docs in `docs/`; ADRs in `docs/adr/`; review feedback logs in `docs/spec-feedback/` and `docs/code-review-feedback/`
- All docs/ content in English
- ADRs are **append-only** — add new ones to supersede; never modify or delete past ADRs
- Format: use template in `docs/adr/README.md`
- Before documenting what a shared code path sends or records, check its behaviour for every provider/protocol that reaches it (read the library source), state guarantees with their actual scope, and when a fix changes behaviour, update docs/, wiki/, README and same-branch ADRs in the same change (CRF-005, CRF-007, CRF-011) Before writing "never", "always" or "every" about a library's behaviour, list the library's other paths that do the same action (background threads, `at_exit` hooks, retries) and name which of them the claim covers (CRF-163).
- When an ADR or comment summarises a research.md decision, take the cause, numbers and alternatives from the cited R-NNN section in the same step; every alternative listed must appear in research with the same reason (CRF-023, CRF-032)
- Before a doc or comment says a condition is redundant, unreachable or defence in depth, remove it and run the tests, and name the Redmine methods that make it so (CRF-129)

## Review Feedback Logs
- When the user asks you to correct a specification (`specs/` artifacts such as spec.md, plan.md, tasks.md, or design docs), record the feedback with the `record-spec-feedback` skill after applying the fix.
- When a code review (GitHub Copilot PR review or a local AI review) leads to a code change, record it with the `record-code-review-feedback` skill.
- Do not record typo-only or wording-only fixes, or review findings that were not adopted.
- Before writing a specification, read the index in `docs/spec-feedback/README.md` and the entries relevant to the feature. Before writing or changing code (including tests), read `docs/code-review-feedback/README.md` likewise.
- Logs are append-only (except for updating an entry's **Promoted to** field when its rule is promoted), in English, and follow the template in each README.

## Internationalization
- All user-facing text via `config/locales/*.yml` using `t()` helper
- Support English (en) and Japanese (ja)

## Key Integration Points
- **Hooks**: `init.rb` (registration), `lib/redmine_ai_helper/view_hook.rb` (UI)
- **Patches**: `*_patch.rb` files extend Redmine core classes
- **MCP servers**: `McpServerLoader` generates one `SubMcpAgent` per `config.json` entry
- **MCP endpoint**: `lib/redmine_ai_helper/mcp/` exposes Redmine tools as stateless MCP server via `AiHelperMcpController`
- **Chat gateway**: `lib/redmine_ai_helper/chat_channel/` — Slack/Discord bridge, runs as separate process (`bundle exec rake redmine:plugins:ai_helper:chat_channel:gateway`)
- **Health reports**: `AiHelperHealthReport`; PDF export via `lib/redmine_ai_helper/export/pdf/`
- **Multi-modal**: Images/PDFs/audio sent to LLM via `BaseAgent#chat(with:)` — disk paths never embedded in JSON/text prompts

## Linting & Quality
- **Rubocop**: after modifying any Ruby source file, always run `rubocop --ignore-parent-exclusion` and fix all offenses before finishing; config in `.rubocop.yml`. Use the `/rubocop` skill for the full fix workflow including auto-correction and test verification.
- **Reek**: code smell detection
- **Brakeman**: security scanning
- **YARD**: doc coverage (must be 100%)
- **qlty**: config in `.qlty/qlty.toml` (actionlint, checkov, markdownlint, prettier, shellcheck, trufflehog)

<!-- SPECKIT START -->
## Active Technologies
- Ruby 3.x / Rails 7.2 + RubyLLM, ActiveRecord (Redmine ORM)
- Testing: mocha (mocking), shoulda (assertions)
- Connection test results are not persisted
- Auto-fetch uses `RubyLLM::Providers::OpenAI / Anthropic / Gemini`; no DB changes (in-memory only)
- Ruby 3.x / Rails 7.2 (Redmine 6.x plugin) + RubyLLM, ActiveRecord (Redmine ORM) (010-model-profile-copy)
- Existing `ai_helper_model_profiles` table (no new migration required) (010-model-profile-copy)

## Recent Changes
- 007-vector-model-profile: Added vector model profile support; adds `use_vector_model_profile` and `vector_model_profile_id` columns to the existing `ai_helper_settings` table (MySQL/PostgreSQL)

For additional context about technologies to be used, project structure,
shell commands, and other important information, read the current plan
<!-- SPECKIT END -->

<!-- BEGIN token-budget concise-mode -->

## Token Budget — concise mode (active)

When executing any `/speckit.*` command (constitution, specify,
clarify, plan, tasks, analyze, implement, checklist,
token-budget.*), follow these output rules:

- Do not narrate plans, intentions, or steps. Run them.
- Do not recap the user's prompt back to them.
- Do not announce file writes ("I'll create...", "Now writing..."). Just write.
- After completing the command, output only:
  1. The list of files created or changed, one per line.
  2. Any blocking question or unmet assumption, in one sentence.
  3. The single line "Done." if there is nothing else to report.
- Tables, fenced code, and structured data inside artifacts are
  unaffected — this rule governs only the chat-channel prose around
  them.
- Override on request: if the user explicitly asks "explain", "walk
  me through", "why", or "what did you do", drop concise mode for
  that single reply and answer normally.

These rules apply only inside `/speckit.*` workflows. Conversational
replies outside SDD steps are not affected.

<!-- END token-budget concise-mode -->
