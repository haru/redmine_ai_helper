// Runs once after the tests: fails the run when an API key was written to any
// file produced so far (FR-008, R-009, V8). The final HTML/JSON report is
// written after this hook, so the secret scan reporter checks it again.
import { scanRunArtifacts } from "./lib/scan_roots.js";

export default async function globalTeardown() {
  const message = scanRunArtifacts();
  if (message) {
    throw new Error(message);
  }
}
