/* fetchJson with retry, for the browser (window.Net) and Node tests.
   Retry only when it may help: network errors and 5xx answers. Never retry 4xx (the request itself is wrong). */
(function (root) {
  'use strict';

  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  /**
   * options: { retries = 2, delayMs = 400, fetchImpl = fetch, init = {} }
   * Waits delayMs, then delayMs * 2, ... between tries.
   * Resolves with { status, body } for any 2xx-4xx answer (body = parsed JSON or null).
   * Rejects with an Error after the last failed try (5xx or network error).
   */
  async function fetchJson(url, options = {}) {
    const { retries = 2, delayMs = 400, init = {} } = options;
    const doFetch = options.fetchImpl || ((...args) => fetch(...args));
    let lastError = new Error('Request failed');

    for (let attempt = 0; attempt <= retries; attempt += 1) {
      try {
        const res = await doFetch(url, init);
        if (res.status < 500) {
          let body = null;
          try {
            body = await res.json();
          } catch (parseError) {
            body = null;
          }
          return { status: res.status, body };
        }
        lastError = new Error(`HTTP ${res.status}`);
      } catch (error) {
        lastError = error;
      }
      if (attempt < retries) await sleep(delayMs * 2 ** attempt);
    }
    throw lastError;
  }

  const api = { fetchJson, sleep };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.Net = api;
})(this);
