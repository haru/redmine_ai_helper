// Reader for e2e/.run/llm_calls.jsonl, written by e2e/server/llm_call_recorder.rb
// (one line per RubyLLM::Provider#complete call, R-006).
import fs from "node:fs";
import { PROVIDER_IDS } from "./selection.js";

/** Outcomes the recorder writes: the provider call returned, or raised. */
const STATUSES = ["ok", "error"];

/**
 * @param {string} text - contents of llm_calls.jsonl
 * @returns {{provider: string, model: string, status: string}[]} the calls in file order
 * @throws {Error} on a malformed line, an unknown provider, a missing model or an unknown status
 */
export function parseCalls(text) {
  const lines = text.split("\n");
  // The recorder ends every record with a newline; any other empty line is malformed.
  if (lines[lines.length - 1] === "") {
    lines.pop();
  }
  return lines.map((line, index) => {
    const where = `llm_calls.jsonl line ${index + 1}`;
    if (line === "") {
      throw new Error(`${where}: empty line`);
    }
    let record;
    try {
      record = JSON.parse(line);
    } catch (error) {
      throw new Error(`${where}: not valid JSON (${error.message})`, { cause: error });
    }
    if (record === null || typeof record !== "object" || Array.isArray(record)) {
      throw new Error(`${where}: not a JSON object`);
    }
    if (!PROVIDER_IDS.includes(record.provider)) {
      throw new Error(`${where}: unknown provider "${record.provider}"`);
    }
    if (typeof record.model !== "string" || record.model === "") {
      throw new Error(`${where}: model is missing`);
    }
    if (!STATUSES.includes(record.status)) {
      throw new Error(`${where}: status ${JSON.stringify(record.status)} is not one of ${STATUSES.join(", ")}`);
    }
    return { provider: record.provider, model: record.model, status: record.status };
  });
}

/**
 * @param {string} file - path of llm_calls.jsonl
 * @returns {{provider: string, model: string, status: string}[]} the calls; none while the server has not made one (the file is created by the first call)
 */
export function readCalls(file) {
  let text;
  try {
    text = fs.readFileSync(file, "utf8");
  } catch (error) {
    if (error.code === "ENOENT") {
      return [];
    }
    throw error;
  }
  return parseCalls(text);
}

/**
 * @param {{provider: string, model: string, status: string}[]} calls - calls to classify
 * @param {{id: string, baseModel: string, thinkModel: string}} config - provider id and model names of the provider under test
 * @returns {{base: number, think: number, other: number, failed: number}} number of successful calls per model class, and of calls that raised (a failed call never counts as an answer). A successful call to another provider, or to another model, counts as other.
 * @throws {Error} on a call whose status is neither ok nor error
 */
export function countCalls(calls, config) {
  const counts = { base: 0, think: 0, other: 0, failed: 0 };
  for (const call of calls) {
    switch (call.status) {
      case "error":
        counts.failed += 1;
        break;
      case "ok":
        if (call.provider !== config.id) {
          counts.other += 1;
        } else if (call.model === config.baseModel) {
          counts.base += 1;
        } else if (call.model === config.thinkModel) {
          counts.think += 1;
        } else {
          counts.other += 1;
        }
        break;
      default:
        throw new Error(`countCalls: unknown call status ${JSON.stringify(call.status)}`);
    }
  }
  return counts;
}
