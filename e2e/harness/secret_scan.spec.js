import { test, expect } from "@playwright/test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { scanForSecrets, secretsFromEnv, leakMessage } from "../lib/secret_scan.js";

const KEY = "sk-test-0123456789abcdef";

/**
 * @returns {string} a fresh temporary directory
 */
function tempDir() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "e2e-scan-"));
  tempDirs.push(dir);
  return dir;
}

/** Directories created by tempDir, removed after each test. */
const tempDirs = [];

test.afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test.describe("scanForSecrets", () => {
  test("finds a secret in a file and reports the file and the variable name, never the value", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "log.txt"), `access_key=${KEY}\n`);
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY } });
    expect(result.matches).toEqual([{ file: path.join(dir, "log.txt"), name: "E2E_OPEN_AI_KEY" }]);
    expect(JSON.stringify(result)).not.toContain(KEY);
  });

  test("finds a secret in a nested directory", () => {
    const dir = tempDir();
    fs.mkdirSync(path.join(dir, "a", "b"), { recursive: true });
    fs.writeFileSync(path.join(dir, "a", "b", "deep.json"), JSON.stringify({ key: KEY }));
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_GEMINI_KEY: KEY } });
    expect(result.matches.map((match) => match.file)).toEqual([path.join(dir, "a", "b", "deep.json")]);
  });

  test("finds a secret inside a binary file", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "db.sqlite3"), Buffer.concat([Buffer.from([0, 255, 1, 128]), Buffer.from(KEY), Buffer.from([0, 0])]));
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_ANTHROPIC_KEY: KEY } });
    expect(result.matches.length).toBe(1);
  });

  test("a clean tree has no match and reports how many files were scanned", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "one.txt"), "nothing here");
    fs.writeFileSync(path.join(dir, "two.txt"), "nothing here either");
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY } });
    expect(result).toEqual({ scanned: 2, matches: [] });
  });

  test("a blank secret is ignored: it would match every file", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "one.txt"), "anything");
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: "", E2E_GEMINI_KEY: "   ", E2E_ANTHROPIC_KEY: KEY } });
    expect(result.matches).toEqual([]);
  });

  test("the same file matching two secrets is reported once per variable", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "both.txt"), `${KEY} and other-secret-value`);
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY, E2E_GEMINI_KEY: "other-secret-value" } });
    expect(result.matches.map((match) => match.name)).toEqual(["E2E_OPEN_AI_KEY", "E2E_GEMINI_KEY"]);
  });

  test("an excluded directory is not scanned and not counted", () => {
    const dir = tempDir();
    fs.mkdirSync(path.join(dir, "db"));
    fs.writeFileSync(path.join(dir, "db", "app.sqlite3"), KEY);
    fs.writeFileSync(path.join(dir, "log.txt"), "clean");
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY }, exclude: [path.join(dir, "db")] });
    expect(result).toEqual({ scanned: 1, matches: [] });
  });

  test("a file outside the excluded directory is still scanned", () => {
    const dir = tempDir();
    fs.mkdirSync(path.join(dir, "db"));
    fs.writeFileSync(path.join(dir, "db-notes.txt"), KEY);
    const result = scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY }, exclude: [path.join(dir, "db")] });
    expect(result.matches.length).toBe(1);
  });

  test("a root that does not exist is an error", () => {
    expect(() => scanForSecrets({ roots: [path.join(os.tmpdir(), "e2e-scan-missing")], secrets: { E2E_OPEN_AI_KEY: KEY } }))
      .toThrow(/e2e-scan-missing/);
  });

  test("a root that is a file is an error", () => {
    const dir = tempDir();
    const file = path.join(dir, "file.txt");
    fs.writeFileSync(file, "x");
    expect(() => scanForSecrets({ roots: [file], secrets: { E2E_OPEN_AI_KEY: KEY } })).toThrow(/secret scan: .*file\.txt is not a directory/);
  });

  test("a symbolic link is an error: the scan does not model it", () => {
    const dir = tempDir();
    fs.writeFileSync(path.join(dir, "target.txt"), "x");
    fs.symlinkSync(path.join(dir, "target.txt"), path.join(dir, "link.txt"));
    expect(() => scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: KEY } })).toThrow(/link\.txt/);
  });

  test("no secret at all is an error: nothing would be checked", () => {
    const dir = tempDir();
    expect(() => scanForSecrets({ roots: [dir], secrets: { E2E_OPEN_AI_KEY: "" } })).toThrow(/no secret/);
  });

  test("no root is an error", () => {
    expect(() => scanForSecrets({ roots: [], secrets: { E2E_OPEN_AI_KEY: KEY } })).toThrow(/no root/);
  });
});

test.describe("secretsFromEnv", () => {
  test("takes every E2E_*_KEY variable, including providers that are not selected", () => {
    const env = { E2E_OPEN_AI_KEY: "a", E2E_GEMINI_KEY: "b", E2E_OPEN_AI_BASE_MODEL: "m", HOME: "/root" };
    expect(secretsFromEnv(env)).toEqual({ E2E_OPEN_AI_KEY: "a", E2E_GEMINI_KEY: "b" });
  });

  test("skips blank values", () => {
    expect(secretsFromEnv({ E2E_OPEN_AI_KEY: " ", E2E_GEMINI_KEY: "b" })).toEqual({ E2E_GEMINI_KEY: "b" });
  });
});

test.describe("leakMessage", () => {
  test("is null when nothing was found", () => {
    expect(leakMessage({ scanned: 3, matches: [] })).toBeNull();
  });

  test("names every file and variable and the number of files scanned", () => {
    const message = leakMessage({ scanned: 7, matches: [{ file: "/a/b.txt", name: "E2E_OPEN_AI_KEY" }, { file: "/c.db", name: "E2E_GEMINI_KEY" }] });
    expect(message).toContain("7 files scanned");
    expect(message).toContain("E2E_OPEN_AI_KEY found in /a/b.txt");
    expect(message).toContain("E2E_GEMINI_KEY found in /c.db");
  });
});
