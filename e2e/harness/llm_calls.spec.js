import { test, expect } from "@playwright/test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { parseCalls, readCalls, countCalls } from "../lib/llm_calls.js";

const CONFIG = { id: "openai", baseModel: "base-m", thinkModel: "think-m" };

test.describe("parseCalls", () => {
  test("parses one record per line", () => {
    const text = '{"provider":"openai","model":"base-m","status":"ok"}\n{"provider":"gemini","model":"think-m","status":"error"}\n';
    expect(parseCalls(text)).toEqual([
      { provider: "openai", model: "base-m", status: "ok" },
      { provider: "gemini", model: "think-m", status: "error" },
    ]);
  });

  test("an empty text has no calls", () => {
    expect(parseCalls("")).toEqual([]);
  });

  test("a malformed line is an error naming the line number", () => {
    expect(() => parseCalls('{"provider":"openai","model":"m","status":"ok"}\n{oops\n')).toThrow(/line 2: not valid JSON/);
  });

  test("an unknown provider is an error", () => {
    expect(() => parseCalls('{"provider":"mistral","model":"m","status":"ok"}\n')).toThrow(/mistral/);
  });

  test("a record without a model is an error", () => {
    expect(() => parseCalls('{"provider":"openai","status":"ok"}\n')).toThrow(/model/);
  });

  test("an empty or non-string model is an error", () => {
    expect(() => parseCalls('{"provider":"openai","model":"","status":"ok"}\n')).toThrow(/line 1: model is missing/);
    expect(() => parseCalls('{"provider":"openai","model":7,"status":"ok"}\n')).toThrow(/line 1: model is missing/);
  });

  test("an empty line inside the text is an error naming its line number", () => {
    const record = '{"provider":"openai","model":"m","status":"ok"}';
    expect(() => parseCalls(`${record}\n\n${record}\n`)).toThrow(/line 2: empty line/);
  });

  test("the lines of the Ruby recorder's test fixture parse (shared contract with llm_call_recorder_test.rb)", () => {
    const fixture = fs.readFileSync(new URL("./fixtures/llm_calls.jsonl", import.meta.url), "utf8");
    expect(parseCalls(fixture)).toEqual([
      { provider: "openai", model: "gpt-base", status: "ok" },
      { provider: "anthropic", model: "claude-think", status: "error" },
    ]);
  });

  test("a record that is not an object is an error", () => {
    expect(() => parseCalls("[1]\n")).toThrow(/line 1: not a JSON object/);
  });
});

test.describe("parseCalls status", () => {
  test("a record without a status is an error", () => {
    expect(() => parseCalls('{"provider":"openai","model":"m"}\n')).toThrow(/line 1: status/);
  });

  test("an unknown status is an error", () => {
    expect(() => parseCalls('{"provider":"openai","model":"m","status":"maybe"}\n')).toThrow(/line 1: status "maybe"/);
  });
});

test.describe("readCalls", () => {
  test("a file that does not exist yet has no calls", () => {
    expect(readCalls(path.join(os.tmpdir(), "e2e-no-such-file.jsonl"))).toEqual([]);
  });

  test("reads and parses an existing file", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "e2e-calls-"));
    const file = path.join(dir, "calls.jsonl");
    fs.writeFileSync(file, '{"provider":"openai","model":"base-m","status":"ok"}\n');
    try {
      expect(readCalls(file)).toEqual([{ provider: "openai", model: "base-m", status: "ok" }]);
    } finally {
      fs.rmSync(dir, { recursive: true });
    }
  });

  test("a path that cannot be read as a file is an error", () => {
    expect(() => readCalls(os.tmpdir())).toThrow(/EISDIR/);
  });
});

test.describe("countCalls", () => {
  const call = (model, status = "ok") => ({ provider: "openai", model, status });

  test("counts successful Base, Think and other models separately", () => {
    const calls = [call("base-m"), call("base-m"), call("think-m"), call("other-m")];
    expect(countCalls(calls, CONFIG)).toEqual({ base: 2, think: 1, other: 1, failed: 0 });
  });

  test("a failed call is counted as failed and not as a Base or Think call", () => {
    const calls = [call("base-m"), call("base-m", "error"), call("think-m", "error")];
    expect(countCalls(calls, CONFIG)).toEqual({ base: 1, think: 0, other: 0, failed: 2 });
  });

  test("a successful call to another provider is counted as other even with a known model name", () => {
    const calls = [{ provider: "gemini", model: "base-m", status: "ok" }];
    expect(countCalls(calls, CONFIG)).toEqual({ base: 0, think: 0, other: 1, failed: 0 });
  });

  test("a call with a status that is neither ok nor error is an error", () => {
    expect(() => countCalls([call("base-m", "maybe")], CONFIG)).toThrow(/unknown call status "maybe"/);
    expect(() => countCalls([{ provider: "openai", model: "base-m" }], CONFIG)).toThrow(/unknown call status/);
  });

  test("no calls count as zero", () => {
    expect(countCalls([], CONFIG)).toEqual({ base: 0, think: 0, other: 0, failed: 0 });
  });
});
