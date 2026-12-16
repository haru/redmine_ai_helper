// Scans the E2E output for API keys (FR-008, R-009).
import fs from "node:fs";
import path from "node:path";

/**
 * @param {Record<string, string|undefined>} env - environment
 * @returns {Record<string, string>} every non-blank E2E_*_KEY variable (all providers, selected or not)
 */
export function secretsFromEnv(env) {
  return Object.fromEntries(
    Object.entries(env).filter(([name, value]) => /^E2E_.+_KEY$/.test(name) && value !== undefined && value.trim() !== ""),
  );
}

/**
 * Lists the files under a directory, depth first.
 * @param {string} dir - directory to walk
 * @param {string[]} exclude - exact paths (files or directories) to skip
 * @returns {string[]} absolute-or-relative file paths as given by `dir`
 * @throws {Error} on anything that is not a regular file or a directory
 */
function filesUnder(dir, exclude) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (exclude.includes(full)) {
      return [];
    }
    if (entry.isDirectory()) {
      return filesUnder(full, exclude);
    }
    if (entry.isFile()) {
      return [full];
    }
    throw new Error(`secret scan does not model ${entry.isSymbolicLink() ? "a symbolic link" : "this file type"}: ${full}`);
  });
}

/**
 * Looks for secrets in every file under the roots. Files are read as bytes, so
 * binary files such as screenshots are covered (the SQLite database is skipped by the callers' exclude list, see scan_roots.js).
 * @param {{roots: string[], secrets: Record<string, string>, exclude?: string[]}} options - directories to scan, secret values by variable name, and exact paths to skip
 * @returns {{scanned: number, matches: {file: string, name: string}[]}} number of files read and the files containing a secret, by variable name; the values are never part of the result
 * @throws {Error} when there is no root or no secret, a root is missing or not a directory, or an entry is not modelled
 */
export function scanForSecrets({ roots, secrets, exclude = [] }) {
  if (roots.length === 0) {
    throw new Error("secret scan: no root to scan");
  }
  const needles = Object.entries(secrets)
    .filter(([, value]) => value.trim() !== "")
    .map(([name, value]) => [name, Buffer.from(value.trim())]);
  if (needles.length === 0) {
    throw new Error("secret scan: no secret to look for (every E2E_*_KEY is blank)");
  }
  const files = roots.flatMap((root) => {
    let stat;
    try {
      stat = fs.statSync(root);
    } catch (error) {
      throw new Error(`secret scan: cannot read ${root} (${error.code})`, { cause: error });
    }
    if (!stat.isDirectory()) {
      throw new Error(`secret scan: ${root} is not a directory`);
    }
    return filesUnder(root, exclude);
  });
  const matches = [];
  for (const file of files) {
    const content = fs.readFileSync(file);
    for (const [name, needle] of needles) {
      if (content.includes(needle)) {
        matches.push({ file, name });
      }
    }
  }
  return { scanned: files.length, matches };
}

/**
 * @param {{scanned: number, matches: {file: string, name: string}[]}} result - result of scanForSecrets
 * @returns {string|null} a message naming each file and variable (never a value), or null when nothing was found
 */
export function leakMessage({ scanned, matches }) {
  if (matches.length === 0) {
    return null;
  }
  const detail = matches.map((match) => `${match.name} found in ${match.file}`).join("\n  ");
  return `API key written to a run artifact (${scanned} files scanned):\n  ${detail}`;
}
