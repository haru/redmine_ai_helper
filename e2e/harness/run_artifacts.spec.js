import { test, expect } from "@playwright/test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { SCAN_ROOTS, scanRunArtifacts } from "../lib/scan_roots.js";
import SecretScanReporter from "../lib/secret_scan_reporter.js";

const KEY = "sk-harness-run-artifacts-0123456789";
const ENV = { E2E_OPEN_AI_KEY: KEY };
const LEAK_DIR = path.join(SCAN_ROOTS[1], "harness-leak");

test.describe("scanRunArtifacts", () => {
  test.afterEach(() => {
    fs.rmSync(LEAK_DIR, { recursive: true, force: true });
    delete process.env.E2E_OPEN_AI_KEY;
  });

  test("creates the roots a run did not create and finds nothing in them", () => {
    const parent = fs.mkdtempSync(path.join(os.tmpdir(), "e2e-roots-"));
    const roots = [path.join(parent, "a"), path.join(parent, "b")];
    try {
      expect(scanRunArtifacts(ENV, roots)).toBeNull();
      for (const root of roots) {
        expect(fs.statSync(root).isDirectory()).toBe(true);
      }
    } finally {
      fs.rmSync(parent, { recursive: true, force: true });
    }
  });

  test("names the variable and the file of a leaked key, never the value", () => {
    fs.mkdirSync(LEAK_DIR, { recursive: true });
    fs.writeFileSync(path.join(LEAK_DIR, "leak.txt"), KEY);
    const message = scanRunArtifacts(ENV);
    expect(message).toContain("E2E_OPEN_AI_KEY");
    expect(message).toContain(path.join(LEAK_DIR, "leak.txt"));
    expect(message).not.toContain(KEY);
  });

  test("the reporter returns a failed status for a leaked key and nothing otherwise", () => {
    process.env.E2E_OPEN_AI_KEY = KEY;
    const reporter = new SecretScanReporter();
    expect(reporter.onEnd()).toBeUndefined();

    fs.mkdirSync(LEAK_DIR, { recursive: true });
    fs.writeFileSync(path.join(LEAK_DIR, "leak.txt"), KEY);
    const write = process.stderr.write;
    let written = "";
    process.stderr.write = (chunk) => {
      written += chunk;
      return true;
    };
    try {
      expect(reporter.onEnd()).toEqual({ status: "failed" });
    } finally {
      process.stderr.write = write;
    }
    expect(written).toContain("E2E_OPEN_AI_KEY");
    expect(written).not.toContain(KEY);
  });

  test("the reporter does not print to the terminal by itself", () => {
    expect(new SecretScanReporter().printsToStdio()).toBe(false);
  });
});
