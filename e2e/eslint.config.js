import js from "@eslint/js";
import globals from "globals";

// Lint rules for the Playwright E2E suite only. The main eslint.config.js
// ignores e2e/** so that `npm run lint` keeps its target (R-011).
export default [
  {
    files: ["**/*.js"],
    languageOptions: {
      sourceType: "module",
      globals: { ...globals.node, ...globals.browser },
    },
    rules: {
      ...js.configs.recommended.rules,
      "no-var": "error",
      "prefer-const": "error",
      eqeqeq: ["error", "smart"],
      curly: "error",
      "no-unused-vars": ["error", { argsIgnorePattern: "^_" }],
    },
  },
  {
    ignores: [".run/**", "test-results/**", "playwright-report/**"],
  },
];
