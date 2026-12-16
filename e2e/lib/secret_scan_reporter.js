// Last reporter of the run: scans the finished HTML and JSON reports for API
// keys, which globalTeardown cannot see because Playwright writes them after it
// (FR-008, R-009). The HTML report stores its data zipped, so the JSON report
// next to it carries the same titles, errors and attachment names in plain text.
import { scanRunArtifacts } from "./scan_roots.js";

export default class SecretScanReporter {
  /**
   * @returns {boolean} false: this reporter writes nothing to the terminal unless it finds a key
   */
  printsToStdio() {
    return false;
  }

  /**
   * @returns {{status: string}|undefined} a failed status when a key was found in an artifact
   */
  onEnd() {
    const message = scanRunArtifacts();
    if (message) {
      process.stderr.write(`${message}\n`);
      return { status: "failed" };
    }
    return undefined;
  }
}
