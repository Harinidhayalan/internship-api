'use strict';
const express = require('express');
const { ok, fail } = require('./app-helpers');

/**
 * GET /health -> 200 { status: "ok", data: { uptime_s, version } }        (is the process alive?)
 * GET /ready  -> 200 { status: "ok", data: { db: "ok" } } when SELECT 1 works,
 *                503 { status: "error", error: { code: "NOT_READY", message } } when it throws.
 * Hosts call these paths to decide whether to restart the app or send it traffic.
 * Keep them fast and do not log every call (they run every few seconds).
 */
function healthRouter(db, { version = process.env.APP_VERSION || 'dev', logger } = {}) {
  const router = express.Router();

  router.get('/health', (req, res) => ok(res, { uptime_s: Math.round(process.uptime()), version }));

  router.get('/ready', (req, res) => {
    try {
      db.prepare('SELECT 1').get();
      return ok(res, { db: 'ok' });
    } catch (error) {
      // Details go to the log only, never into the answer.
      if (logger) logger.error('not ready', { reason: error.message, request_id: req.id });
      return fail(res, 503, 'NOT_READY', 'Service is not ready');
    }
  });

  return router;
}

module.exports = { healthRouter };
