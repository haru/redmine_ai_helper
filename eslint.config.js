import js from "@eslint/js";
import jsdoc from "eslint-plugin-jsdoc";
import globals from "globals";

// This repo's lint rules are enforced as "error", not "warn" (see ADR-027:
// warnings are routinely ignored, so a truthful baseline at "error" gives
// the same regression signal without that risk). eslint-plugin-jsdoc's
// recommended preset ships every rule at "warn"; promote them all to
// "error" here rather than one-by-one, so a future plugin upgrade that adds
// a rule to the preset inherits the same policy automatically.
const jsdocRecommendedRules = Object.fromEntries(
  Object.entries(jsdoc.configs["flat/recommended"].rules).map(([rule, severity]) => [
    rule,
    severity === "warn" ? "error" : severity,
  ]),
);

export default [
  {
    files: ["assets/javascripts/**/*.js"],
    plugins: { jsdoc },
    languageOptions: {
      sourceType: "script",
      globals: {
        ...globals.browser,
        // Supplied by ERB inline scripts, referenced as bare identifiers
        ai_helper_urls: "writable",
        // window.ai_helper is assigned (not declared with let/const/var), so
        // the bare identifier used throughout ai_helper.js needs a global.
        ai_helper: "writable",
        // Assigned via `window.AiHelperMarkdownParser = class {...}` (no local
        // declaration), then referenced as a bare identifier from other files.
        AiHelperMarkdownParser: "readonly",
        AiHelperFrameRenderer: "readonly",
        // Health report chart scripts assign themselves to window
        // (assets/javascripts/project_health/ai_helper_chart_directive.js,
        //  ai_helper_health_report_chart.js).
        AiHelperChartDirective: "readonly",
        AiHelperHealthReportChart: "readonly",
        CommandCompletion: "readonly",
        // Redmine core globals (app/assets/javascripts/application-legacy.js),
        // referenced as bare identifiers from inline `onclick` bridges.
        toggleFieldset: "readonly",
        showAndScrollTo: "readonly",
      },
    },
    rules: {
      ...js.configs.recommended.rules,
      ...jsdocRecommendedRules,
      // AGENTS.md requires JSDoc on every class and non-trivial method; the
      // recommended preset's default `require` only covers top-level
      // `function` declarations, so widen it to classes, ES6 class methods,
      // and the `foo = function () {}` class-field method style used
      // throughout this codebase (see ai_helper.js). Deliberately narrower
      // than `require: { FunctionExpression: true }`: that also flags every
      // nested callback assigned to a property (e.g. `xhr.onload = function
      // () {}`), which is implementation detail, not the "class/method" API
      // surface AGENTS.md means to document. Targeting
      // `PropertyDefinition > FunctionExpression` via `contexts` instead
      // catches only a class-field method's own top-level assignment.
      "jsdoc/require-jsdoc": [
        "error",
        {
          require: {
            ClassDeclaration: true,
            ClassExpression: true,
            FunctionDeclaration: true,
            MethodDefinition: true,
          },
          contexts: ["PropertyDefinition > FunctionExpression", "PropertyDefinition > ArrowFunctionExpression"],
        },
      ],
      "no-var": "error",
      "prefer-const": "error",
      // Callback signatures sometimes need a positional parameter that isn't
      // used (e.g. a shared callback shape); the codebase already marks
      // those with a leading underscore.
      "no-unused-vars": ["error", { argsIgnorePattern: "^_" }],

      // Naming convention: everything is camelCase except the handful of
      // ERB<->JS bridge identifiers that intentionally mirror the Ruby/ERB
      // side's snake_case naming (see the `globals` block above and
      // AGENTS.md's ERB/JS separation guidelines).
      camelcase: [
        "error",
        {
          properties: "never",
          allow: ["^ai_helper$", "^ai_helper_urls$", "^ai_helper_generate_reply$"],
        },
      ],

      // Explicitness.
      eqeqeq: ["error", "smart"],
      curly: "error",
      "no-implicit-coercion": "error",

      // File/function size limits and complexity control. Ratchet policy:
      // only ever lowered, never raised, as files/functions get split up.
      // See ADR-027.
      "max-lines": ["error", { max: 400, skipBlankLines: true, skipComments: true }],
      "max-lines-per-function": ["error", { max: 90, skipBlankLines: true, skipComments: true }],
      complexity: ["error", 14],
      "max-depth": ["error", 3],
      "max-params": ["error", 6],
    },
  },
  {
    // AiHelperAutoCompletion/AiHelperAssignmentSuggestion are declared via
    // `class X {...}` in their own files (ai_helper_auto_completion.js,
    // ai_helper_assignment_suggestion.js) and referenced as bare identifiers
    // from these consuming files. Scoped here (not globally) so linting the
    // declaring files themselves doesn't conflict with their own class
    // declaration (no-redeclare).
    files: [
      "assets/javascripts/autocompletion/ai_helper_issue_autocompletion.js",
      "assets/javascripts/autocompletion/ai_helper_wiki_autocompletion.js",
    ],
    languageOptions: {
      globals: {
        AiHelperAutoCompletion: "readonly",
        AiHelperAssignmentSuggestion: "readonly",
        // Declared via `class AiHelperTypoChecker {...}` in
        // ai_helper_typo_checker.js and referenced for its initFromConfig factory
        AiHelperTypoChecker: "readonly",
      },
    },
  },
  {
    // AiHelperCollapsibleFieldset is declared via `const X = (() => {...})()`
    // in ai_helper_collapsible_fieldset.js and referenced as a bare
    // identifier from these consuming files. Scoped here for the same
    // no-redeclare reason as the block above.
    files: [
      "assets/javascripts/summary/ai_helper_wiki_summary.js",
      "assets/javascripts/summary/ai_helper_issue_summary.js",
    ],
    languageOptions: {
      globals: {
        AiHelperCollapsibleFieldset: "readonly",
      },
    },
  },
  {
    // AiHelperEditorControls is declared via `const X = (() => {...})()` in
    // ai_helper_editor_controls.js and referenced as a bare identifier from
    // these consuming files. Scoped here for the same no-redeclare reason as
    // the blocks above.
    files: [
      "assets/javascripts/autocompletion/ai_helper_issue_autocompletion.js",
      "assets/javascripts/autocompletion/ai_helper_wiki_autocompletion.js",
    ],
    languageOptions: {
      globals: {
        AiHelperEditorControls: "readonly",
      },
    },
  },
  {
    // getSummary/getWikiSummary are declared as `function` in
    // ai_helper_issue_summary.js/ai_helper_wiki_summary.js and referenced as
    // bare identifiers from ai_helper.js and ai_helper_streaming.js
    // (contract B: existing page-scoped global names, kept stable across the
    // refactor). Scoped here so linting the declaring files themselves
    // doesn't conflict with their own function declaration (no-redeclare).
    files: ["assets/javascripts/chat/ai_helper.js", "assets/javascripts/chat/ai_helper_streaming.js"],
    languageOptions: {
      globals: {
        getSummary: "readonly",
        getWikiSummary: "readonly",
      },
    },
  },
  {
    // AiHelperChatPopup is declared (const) in chat/ai_helper_chat_popup.js and
    // called as a bare identifier from chat/ai_helper_chat.js. Scoped to this
    // file so ai_helper_chat_popup.js itself does not redeclare a global.
    files: ["assets/javascripts/chat/ai_helper_chat.js"],
    languageOptions: {
      globals: {
        AiHelperChatPopup: "readonly",
      },
    },
  },
  {
    // AiHelperChatPopupLayout is declared (const) in chat/ai_helper_chat_popup_layout.js
    // and used as a bare identifier by chat/ai_helper_chat_popup.js.
    files: ["assets/javascripts/chat/ai_helper_chat_popup.js"],
    languageOptions: {
      globals: {
        AiHelperChatPopupLayout: "readonly",
      },
    },
  },
  {
    // AiHelper is declared via `class AiHelper {...}` in ai_helper.js and
    // extended (static/prototype) from these files, which are split out
    // purely to stay under max-lines (see ADR-027) — see the comment at the
    // top of ai_helper_streaming.js/ai_helper_history.js. Scoped here for
    // the same no-redeclare reason as the blocks above.
    files: ["assets/javascripts/chat/ai_helper_streaming.js", "assets/javascripts/chat/ai_helper_history.js"],
    languageOptions: {
      globals: {
        AiHelper: "readonly",
      },
    },
  },
  {
    // AiHelperTypoChecker is declared via `class AiHelperTypoChecker {...}`
    // in ai_helper_typo_checker.js and extended (static/prototype) from this
    // file, split out for the same max-lines reason as the block above —
    // see the comment at the top of ai_helper_typo_suggestion_overlay.js.
    files: ["assets/javascripts/typo_checker/ai_helper_typo_suggestion_overlay.js"],
    languageOptions: {
      globals: {
        AiHelperTypoChecker: "readonly",
      },
    },
  },
  {
    // AiHelperAutoCompletion is declared via `class AiHelperAutoCompletion
    // {...}` in ai_helper_auto_completion.js and extended (static/prototype)
    // from this file, split out for the same max-lines reason as the blocks
    // above — see the comment at the top of
    // ai_helper_auto_completion_overlay.js.
    files: ["assets/javascripts/autocompletion/ai_helper_auto_completion_overlay.js"],
    languageOptions: {
      globals: {
        AiHelperAutoCompletion: "readonly",
      },
    },
  },
  {
    // handleGenerateProjectHealthClick/handleProjectHealthExportClick are
    // declared (as `/* exported */`) in ai_helper_project_health_actions.js
    // and referenced here as bare identifiers, for the same max-lines
    // split-file reason as the blocks above.
    files: ["assets/javascripts/project_health/ai_helper_project_health.js"],
    languageOptions: {
      globals: {
        handleGenerateProjectHealthClick: "readonly",
        handleProjectHealthExportClick: "readonly",
      },
    },
  },
  {
    // savedReportContentUrl, swapInSavedReportContent,
    // showSavedReportSwapError, beginReportGeneration and
    // reportGenerationOf are declared in
    // ai_helper_project_health_swap.js (split out purely to stay under
    // max-lines, see ADR-027) and referenced from these files as bare
    // identifiers, for the same split-file reason as the blocks above.
    files: [
      "assets/javascripts/project_health/ai_helper_project_health.js",
      "assets/javascripts/project_health/ai_helper_project_health_actions.js",
    ],
    languageOptions: {
      globals: {
        savedReportContentUrl: "readonly",
        swapInSavedReportContent: "readonly",
        showSavedReportSwapError: "readonly",
        beginReportGeneration: "readonly",
        reportGenerationOf: "readonly",
      },
    },
  },
  {
    // hiddenFieldContainerOf is declared in ai_helper_project_health.js
    // (exposed via window for the load-guard reason) and referenced here as
    // a bare identifier, for the same max-lines split-file reason as the
    // blocks above.
    files: ["assets/javascripts/project_health/ai_helper_project_health_swap.js"],
    languageOptions: {
      globals: {
        hiddenFieldContainerOf: "readonly",
      },
    },
  },
  {
    // appendStreamingChunk/finalizeStreamingContent/removePdfExportButton/
    // handlePdfExport/handleMarkdownExport are declared (as `/* exported */`)
    // in ai_helper_project_health.js and referenced here as bare
    // identifiers, for the same max-lines split-file reason as the blocks
    // above.
    files: ["assets/javascripts/project_health/ai_helper_project_health_actions.js"],
    languageOptions: {
      globals: {
        appendStreamingChunk: "readonly",
        finalizeStreamingContent: "readonly",
        removePdfExportButton: "readonly",
        handlePdfExport: "readonly",
        handleMarkdownExport: "readonly",
      },
    },
  },
  {
    files: ["test/javascript/**/*.js"],
    languageOptions: {
      sourceType: "module",
      globals: {
        ...globals.node,
        ...globals.browser,
        // Redmine core global, referenced directly by a couple of tests
        // that stub out AiHelperCollapsibleFieldset's real implementation.
        toggleFieldset: "readonly",
        describe: "readonly",
        it: "readonly",
        test: "readonly",
        expect: "readonly",
        vi: "readonly",
        beforeEach: "readonly",
        afterEach: "readonly",
        beforeAll: "readonly",
        afterAll: "readonly",
      },
    },
    rules: {
      ...js.configs.recommended.rules,
      camelcase: ["error", { properties: "never" }],
      eqeqeq: ["error", "smart"],
      curly: "error",
      "no-implicit-coercion": "error",
      // Ratchet, same policy and baseline-measurement approach as the
      // assets/javascripts block above (see ADR-027). Baseline measured
      // 2026-08-23: max-lines 1493 (ai_helper_typo_checker.test.js) -> 1500,
      // complexity 12, max-depth 2, max-params 3 (all in helper functions,
      // not in `it`/`describe` bodies).
      //
      // max-lines-per-function is intentionally NOT enforced here: Vitest
      // files wrap their entire contents in one outer `describe()` callback
      // by design (see AGENTS.md's testing conventions), so that callback's
      // line count reflects the whole file, not a maintainability problem.
      "max-lines": ["error", { max: 1500, skipBlankLines: true, skipComments: true }],
      complexity: ["error", 12],
      "max-depth": ["error", 2],
      "max-params": ["error", 3],
    },
  },
  {
    ignores: [
      "node_modules/**",
      "coverage/**",
      "coverage-js/**",
      "app/views/**",
      "public/**",
      ".yardoc/**",
      // E2E code is linted by e2e/eslint.config.js (npm run e2e:lint)
      "e2e/**",
    ],
  },
];
