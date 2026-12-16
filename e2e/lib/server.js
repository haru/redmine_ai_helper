// Address and locale of the E2E Redmine; the single source for the Playwright
// config and the fixtures (e2e/server/start.sh listens on the same port).

/** Origin the E2E server listens on (127.0.0.1 only). */
export const BASE_URL = "http://127.0.0.1:4000";
/** Locale of every browser context (FR-014). */
export const LOCALE = "en";
