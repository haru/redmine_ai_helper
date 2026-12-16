import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { scanForSecrets, secretsFromEnv, leakMessage } from "./secret_scan.js";

const e2eDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

/** Everything a run writes: the E2E Redmine's run directory and Playwright's output. */
export const SCAN_ROOTS = [".run", "test-results", "playwright-report"].map((name) => path.join(e2eDir, name));

/**
 * The E2E database stores the model profiles' API keys by design (the plugin
 * keeps them in `ai_helper_model_profiles`), so it is the one place a key is
 * expected. It is git-ignored and recreated at every run (ADR-087).
 */
export const SCAN_EXCLUDE = [path.join(e2eDir, ".run", "db")];

/**
 * Scans everything a run wrote for the API keys in the environment. Roots
 * Playwright or the server never created (a run that failed before any test,
 * for example when the port is busy) are created first, because the scan
 * needs every root to exist.
 * @param {Record<string, string|undefined>} [env] - environment holding the keys
 * @param {string[]} [roots] - directories to scan (the run's own by default)
 * @returns {string|null} the failure message naming the variable and file of a leak, or null when clean
 */
export function scanRunArtifacts(env = process.env, roots = SCAN_ROOTS) {
  for (const root of roots) {
    fs.mkdirSync(root, { recursive: true });
  }
  return leakMessage(scanForSecrets({ roots, secrets: secretsFromEnv(env), exclude: SCAN_EXCLUDE }));
}
