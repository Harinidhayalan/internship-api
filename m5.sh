#!/usr/bin/env bash
# Run from the repo root:  bash m5.sh
# Adds logging, health checks, request ids, the details dialog and the Milestone 5 tests.
set -e
mkdir -p src scripts test public

cat > package.json <<'EOF_PACKAGE_JSON'
{
  "name": "internship-api",
  "version": "2.0.0",
  "description": "Internship board: Express API, SQLite and a secure application form",
  "main": "src/server.js",
  "scripts": {
    "start": "node src/server.js",
    "seed": "node src/seed.js",
    "smoke": "node scripts/smoke-check.mjs",
    "test": "node --test \"test/**/*.test.js\""
  },
  "engines": { "node": ">=22.13" },
  "dependencies": {
    "better-sqlite3": "^11.5.0",
    "express": "^5.1.0"
  }
}
EOF_PACKAGE_JSON

cat > .env.example <<'EOF__ENV_EXAMPLE'
# Copy to .env for local runs. Never commit .env.
PORT=4000
DB_FILE=./data/board.db
LOG_LEVEL=info
APP_VERSION=1.0.0
# Add new settings here with a safe example value, never a real secret.
EOF__ENV_EXAMPLE

cat > src/app.js <<'EOF_SRC_APP_JS'
'use strict';
const express = require('express');
const path = require('node:path');
const { securityHeaders } = require('./security');
const { requestId } = require('./request-id');
const { createLogger, requestLogger } = require('./logger');
const { healthRouter } = require('./health');
const { applicationsRouter } = require('./applications');
const { ok, fail } = require('./app-helpers');

const MODES = ['Remote', 'Hybrid', 'On-site'];

const toRecord = (row) => ({
  ...row,
  skills: JSON.parse(row.skills),
  applications_open: Number(row.applications_open) === 1,
});

function validateInternship(body, partial = false) {
  const details = [];
  const has = (key) => body[key] !== undefined;
  const text = (key) => typeof body[key] === 'string' && body[key].trim().length > 0;
  const add = (field, message) => details.push({ field, message });

  for (const key of ['title', 'domain', 'location']) {
    if ((!partial || has(key)) && !text(key)) add(key, `${key} is required`);
  }
  if ((!partial || has('mode')) && !MODES.includes(body.mode)) {
    add('mode', `mode must be one of: ${MODES.join(', ')}`);
  }
  if (!partial || has('skills')) {
    if (!Array.isArray(body.skills) || !body.skills.every((s) => typeof s === 'string' && s.trim())) {
      add('skills', 'skills must be an array of non-empty strings');
    }
  }
  if ((!partial || has('openings')) && (!Number.isInteger(body.openings) || body.openings < 0)) {
    add('openings', 'openings must be a non-negative integer');
  }
  if (has('applications_open') && typeof body.applications_open !== 'boolean') {
    add('applications_open', 'applications_open must be true or false');
  }
  return details;
}

function createApp(db, options = {}) {
  const logger = options.logger || createLogger({ level: process.env.LOG_LEVEL || 'info' });
  const app = express();
  app.disable('x-powered-by');
  // Only set this when deployed behind a proxy (see README). Never set it to true blindly.
  if (options.trustProxy !== undefined) app.set('trust proxy', options.trustProxy);
  app.use(requestId()); // first: every later log line can use req.id
  app.use(securityHeaders());
  app.use('/api', healthRouter(db, { logger })); // /api/health and /api/ready, before the request logger
  app.use(requestLogger(logger)); // method, path, status, duration and request id. No query strings, no bodies
  app.use(express.json({ limit: '20kb' }));
  app.use(express.static(path.join(__dirname, '..', 'public')));

  app.use(applicationsRouter(db, { limit: options.applyLimit, logger }));

  // List with search (q), filters (domain, mode) and pagination (page, pageSize).
  app.get('/api/internships', (req, res) => {
    const page = Math.max(parseInt(req.query.page, 10) || 1, 1);
    const pageSize = Math.min(Math.max(parseInt(req.query.pageSize || req.query.limit, 10) || 10, 1), 50);

    const where = [];
    const params = [];
    if (req.query.domain) { where.push('domain = ?'); params.push(String(req.query.domain)); }
    if (req.query.mode) { where.push('mode = ?'); params.push(String(req.query.mode)); }
    if (req.query.q) {
      where.push('(title LIKE ? OR location LIKE ? OR skills LIKE ?)');
      const like = `%${String(req.query.q)}%`;
      params.push(like, like, like);
    }
    const clause = where.length ? `WHERE ${where.join(' AND ')}` : '';

    const { total } = db.prepare(`SELECT COUNT(*) AS total FROM internships ${clause}`).get(...params);
    const rows = db
      .prepare(`SELECT * FROM internships ${clause} ORDER BY id LIMIT ? OFFSET ?`)
      .all(...params, pageSize, (page - 1) * pageSize);

    ok(res, rows.map(toRecord), {
      pagination: { page, pageSize, total, totalPages: Math.max(Math.ceil(total / pageSize), 1) },
    });
  });

  app.get('/api/internships/:id', (req, res) => {
    const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
    if (!row) return fail(res, 404, 'NOT_FOUND', 'Internship not found');
    return ok(res, toRecord(row));
  });

  app.post('/api/internships', (req, res) => {
    const body = req.body || {};
    const details = validateInternship(body);
    if (body.id !== undefined && !/^INT-\d+$/.test(String(body.id))) {
      details.push({ field: 'id', message: 'id must look like INT-125' });
    }
    if (details.length) return fail(res, 400, 'VALIDATION_ERROR', 'Validation failed', details);

    let id = body.id;
    if (!id) {
      const last = db
        .prepare('SELECT id FROM internships ORDER BY CAST(SUBSTR(id, 5) AS INTEGER) DESC LIMIT 1')
        .get();
      id = `INT-${last ? parseInt(last.id.slice(4), 10) + 1 : 101}`;
    }
    if (db.prepare('SELECT 1 FROM internships WHERE id = ?').get(id)) {
      return fail(res, 409, 'DUPLICATE_ID', 'An internship with this id already exists');
    }
    db.prepare(
      'INSERT INTO internships (id, title, domain, mode, location, skills, openings, applications_open) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    ).run(
      id, body.title.trim(), body.domain.trim(), body.mode, body.location.trim(),
      JSON.stringify(body.skills), body.openings, body.applications_open === false ? 0 : 1
    );
    const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(id);
    return ok(res, toRecord(row), {}, 201);
  });

  app.put('/api/internships/:id', (req, res) => {
    const existing = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
    if (!existing) return fail(res, 404, 'NOT_FOUND', 'Internship not found');

    const body = req.body || {};
    const details = validateInternship(body, true);
    if (details.length) return fail(res, 400, 'VALIDATION_ERROR', 'Validation failed', details);

    const cur = toRecord(existing);
    const next = {
      title: body.title !== undefined ? body.title.trim() : cur.title,
      domain: body.domain !== undefined ? body.domain.trim() : cur.domain,
      mode: body.mode !== undefined ? body.mode : cur.mode,
      location: body.location !== undefined ? body.location.trim() : cur.location,
      skills: body.skills !== undefined ? body.skills : cur.skills,
      openings: body.openings !== undefined ? body.openings : cur.openings,
      applications_open: body.applications_open !== undefined ? body.applications_open : cur.applications_open,
    };
    db.prepare(
      'UPDATE internships SET title = ?, domain = ?, mode = ?, location = ?, skills = ?, openings = ?, applications_open = ? WHERE id = ?'
    ).run(
      next.title, next.domain, next.mode, next.location, JSON.stringify(next.skills),
      next.openings, next.applications_open ? 1 : 0, req.params.id
    );
    return ok(res, { id: req.params.id, ...next });
  });

  app.delete('/api/internships/:id', (req, res) => {
    const result = db.prepare('DELETE FROM internships WHERE id = ?').run(req.params.id);
    if (result.changes === 0) return fail(res, 404, 'NOT_FOUND', 'Internship not found');
    return ok(res, { id: req.params.id, deleted: true });
  });

  // 404 and error handlers stay last.
  app.use((req, res) => fail(res, 404, 'NOT_FOUND', 'Route not found'));

  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    if (err.type === 'entity.parse.failed') return fail(res, 400, 'INVALID_JSON', 'Invalid JSON body');
    if (err.type === 'entity.too.large') return fail(res, 413, 'PAYLOAD_TOO_LARGE', 'Request body is too large');
    logger.error('unhandled error', { reason: err.message, request_id: req.id }); // message only: no stack, no request data
    return fail(res, 500, 'INTERNAL_ERROR', 'Something went wrong');
  });

  return app;
}

module.exports = { createApp };
EOF_SRC_APP_JS

cat > src/applications.js <<'EOF_SRC_APPLICATIONS_JS'
'use strict';
const express = require('express');
const { validateApplication } = require('../shared/validate-application');
const { fail, ok } = require('./app-helpers');
const { rateLimit } = require('./security');
const { createLogger } = require('./logger');

/**
 * POST /api/internships/:id/applications
 * 201 { status: "ok", data: { id, internship_id, created_at } }
 * 400 VALIDATION_ERROR (details: [{ field, message }]), 404 NOT_FOUND,
 * 409 APPLICATIONS_CLOSED or DUPLICATE_APPLICATION, 429 RATE_LIMITED
 */
function applicationsRouter(db, { limit = { windowMs: 10 * 60 * 1000, max: 5 }, logger = createLogger() } = {}) {
  const router = express.Router();

  router.post('/api/internships/:id/applications', rateLimit(limit), (req, res) => {
    // 1. Look up the internship (value goes through a ? placeholder).
    const internship = db
      .prepare('SELECT id, applications_open FROM internships WHERE id = ?')
      .get(req.params.id);
    if (!internship) return fail(res, 404, 'NOT_FOUND', 'Internship not found');

    // 2. Closed roles cannot receive applications.
    if (Number(internship.applications_open) === 0) {
      return fail(res, 409, 'APPLICATIONS_CLOSED', 'Applications are closed for this internship.');
    }

    // 3. Same rules as the browser; the server never trusts the client.
    const result = validateApplication(req.body || {});
    if (!result.ok) {
      const details = Object.entries(result.errors).map(([field, message]) => ({ field, message }));
      return fail(res, 400, 'VALIDATION_ERROR', 'Please fix the highlighted fields.', details);
    }

    // 4. Insert with placeholders. The UNIQUE rule (email is NOCASE) stops duplicates.
    const createdAt = new Date().toISOString();
    let info;
    try {
      info = db
        .prepare(
          'INSERT INTO applications (internship_id, name, email, portfolio_url, message, created_at) VALUES (?, ?, ?, ?, ?, ?)'
        )
        .run(
          internship.id,
          result.clean.name,
          result.clean.email,
          result.clean.portfolio_url || null,
          result.clean.message || null,
          createdAt
        );
    } catch (error) {
      if (String(error.message).includes('UNIQUE')) {
        return fail(res, 409, 'DUPLICATE_APPLICATION', 'You have already applied to this internship.');
      }
      throw error;
    }

    // 5. Log ids only. Never the name, email, link or message.
    logger.info('application saved', {
      internship_id: internship.id,
      application_id: Number(info.lastInsertRowid),
      request_id: req.id,
    });
    return ok(
      res,
      { id: Number(info.lastInsertRowid), internship_id: internship.id, created_at: createdAt },
      {},
      201
    );
  });

  return router;
}

module.exports = { applicationsRouter };
EOF_SRC_APPLICATIONS_JS

cat > src/db.js <<'EOF_SRC_DB_JS'
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const Database = require('better-sqlite3');

/** Open (and prepare) a SQLite database. Use ':memory:' in tests. */
function openDb(file = process.env.DB_FILE || './data/board.db') {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(path.resolve(file)), { recursive: true });
  const db = new Database(file);
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(`
    CREATE TABLE IF NOT EXISTS internships (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      domain TEXT NOT NULL,
      mode TEXT NOT NULL,
      location TEXT NOT NULL,
      skills TEXT NOT NULL DEFAULT '[]',
      openings INTEGER NOT NULL DEFAULT 1,
      applications_open INTEGER NOT NULL DEFAULT 1
    );
    CREATE TABLE IF NOT EXISTS applications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      internship_id TEXT NOT NULL REFERENCES internships(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      email TEXT NOT NULL COLLATE NOCASE,
      portfolio_url TEXT,
      message TEXT,
      created_at TEXT NOT NULL,
      UNIQUE (internship_id, email)
    );
  `);
  return db;
}

/** Insert the records that are not in the database yet (safe to run on every start). */
function seed(db, records) {
  const insert = db.prepare(
    'INSERT OR IGNORE INTO internships (id, title, domain, mode, location, skills, openings, applications_open) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
  );
  db.exec('BEGIN');
  try {
    for (const r of records) {
      insert.run(
        r.id, r.title, r.domain, r.mode, r.location,
        JSON.stringify(r.skills || []), r.openings,
        r.applications_open === 0 ? 0 : 1
      );
    }
    db.exec('COMMIT');
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}

module.exports = { openDb, seed };
EOF_SRC_DB_JS

cat > src/server.js <<'EOF_SRC_SERVER_JS'
'use strict';
const { createApp } = require('./app');
const { openDb, seed } = require('./db');
const { createLogger } = require('./logger');
const records = require('../data/internships.json').internships;

const PORT = process.env.PORT || 4000;
const logger = createLogger({ level: process.env.LOG_LEVEL || 'info' });

// Free hosts wipe the disk on every deploy, so the sample data is loaded again on each start.
const db = openDb();
seed(db, records);

// TRUST_PROXY: set to 1 when deployed behind ONE proxy (Render, Railway, Fly). Leave empty locally.
const trustProxy = process.env.TRUST_PROXY ? Number(process.env.TRUST_PROXY) : undefined;

createApp(db, { trustProxy, logger }).listen(PORT, () => {
  logger.info('server started', { port: Number(PORT), version: process.env.APP_VERSION || 'dev' });
});
EOF_SRC_SERVER_JS

cat > src/logger.js <<'EOF_SRC_LOGGER_JS'
'use strict';
// JSON-lines logger with redaction. One line per event, easy to search on any host.
const SENSITIVE = /pass(word)?|token|secret|authori[sz]ation|cookie|e-?mail|phone|api[-_]?key|name$|message$/i;

/**
 * Return a copy of value where every key that matches SENSITIVE (at any depth) is replaced by '[redacted]'.
 * Arrays and nested objects are walked. Strings, numbers and null pass through. The input is not changed.
 */
function redact(value) {
  if (Array.isArray(value)) return value.map(redact);
  if (value instanceof Date) return value.toISOString();
  if (value && typeof value === 'object') {
    const copy = {};
    for (const [key, item] of Object.entries(value)) {
      copy[key] = SENSITIVE.test(key) ? '[redacted]' : redact(item);
    }
    return copy;
  }
  return value;
}

/**
 * createLogger({ write, level }) -> { debug, info, warn, error }
 * Each call write()s one JSON string: { time, level, msg, ...redact(fields) }
 * Levels below `level` are skipped (debug < info < warn < error).
 */
function createLogger({ write = (line) => process.stdout.write(line + '\n'), level = 'info', now = () => new Date().toISOString() } = {}) {
  const order = ['debug', 'info', 'warn', 'error'];
  const log = (lvl) => (msg, fields = {}) => {
    if (order.indexOf(lvl) < order.indexOf(level)) return;
    write(JSON.stringify({ time: now(), level: lvl, msg, ...redact(fields) }));
  };
  return { debug: log('debug'), info: log('info'), warn: log('warn'), error: log('error') };
}

/**
 * Express middleware: one line per request when the response finishes:
 * { msg: 'request', method, path, status, duration_ms, request_id }
 * Uses the path without the query string: queries can hold emails or search terms.
 */
function requestLogger(logger) {
  return function (req, res, next) {
    const started = process.hrtime.bigint();
    const path = req.path; // read now: routers may change it before the response ends
    res.on('finish', () => {
      const durationMs = Math.round(Number(process.hrtime.bigint() - started) / 1e5) / 10; // 0.1 ms steps
      const level = res.statusCode >= 500 ? 'error' : res.statusCode >= 400 ? 'warn' : 'info';
      logger[level]('request', {
        method: req.method,
        path,
        status: res.statusCode,
        duration_ms: durationMs,
        request_id: req.id,
      });
    });
    next();
  };
}

module.exports = { redact, createLogger, requestLogger, SENSITIVE };
EOF_SRC_LOGGER_JS

cat > src/request-id.js <<'EOF_SRC_REQUEST_ID_JS'
'use strict';
// Gives every request an id (or keeps a safe one sent by the caller) and returns it in X-Request-Id.
// Put the id in every log line so one user's problem can be traced through the logs.
const { randomUUID } = require('node:crypto');

const SAFE = /^[A-Za-z0-9_-]{8,64}$/;

function requestId() {
  return function (req, res, next) {
    const incoming = req.get('x-request-id');
    req.id = incoming && SAFE.test(incoming) ? incoming : randomUUID();
    res.set('X-Request-Id', req.id);
    next();
  };
}

module.exports = { requestId };
EOF_SRC_REQUEST_ID_JS

cat > src/health.js <<'EOF_SRC_HEALTH_JS'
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
EOF_SRC_HEALTH_JS

cat > src/seed.js <<'EOF_SRC_SEED_JS'
'use strict';
// npm run seed: put the sample internships into the database (safe to run again).
const { openDb, seed } = require('./db');
const { createLogger } = require('./logger');
const records = require('../data/internships.json').internships;

const logger = createLogger();
const db = openDb();
seed(db, records);
const { total } = db.prepare('SELECT COUNT(*) AS total FROM internships').get();
logger.info('seed complete', { internships: total });
EOF_SRC_SEED_JS

cat > scripts/smoke-check.mjs <<'EOF_SCRIPTS_SMOKE_CHECK_MJS'
// Smoke test for a deployed copy:  node scripts/smoke-check.mjs https://your-app.example.com
// Checks the health endpoints, one list call, one 404 and the security headers. Exit code 1 on any failure.
const base = (process.argv[2] || 'http://localhost:4000').replace(/\/$/, '');
let failed = 0;

async function check(name, fn) {
  const started = Date.now();
  try {
    await fn();
    console.log(`PASS  ${name}  (${Date.now() - started} ms)`);
  } catch (error) {
    failed += 1;
    console.log(`FAIL  ${name}: ${error.message}`);
  }
}

function expect(condition, message) { if (!condition) throw new Error(message); }

await check('GET /api/health is 200', async () => {
  const res = await fetch(`${base}/api/health`);
  expect(res.status === 200, `status ${res.status}`);
});
await check('GET /api/ready is 200', async () => {
  const res = await fetch(`${base}/api/ready`);
  expect(res.status === 200, `status ${res.status}`);
});
await check('list returns the envelope', async () => {
  const body = await (await fetch(`${base}/api/internships?pageSize=1`)).json();
  expect(body.status === 'ok' && Array.isArray(body.data) && body.pagination, 'bad envelope');
});
await check('unknown id is 404 with the error envelope', async () => {
  const res = await fetch(`${base}/api/internships/INT-999`);
  expect(res.status === 404 && (await res.json()).status === 'error', `status ${res.status}`);
});
await check('security headers present', async () => {
  const res = await fetch(`${base}/`);
  for (const h of ['content-security-policy', 'x-content-type-options', 'x-request-id']) expect(res.headers.get(h), `missing ${h}`);
  expect(!res.headers.get('x-powered-by'), 'x-powered-by is still sent');
});
await check('home page loads in under 2 seconds', async () => {
  const started = Date.now();
  const res = await fetch(`${base}/`);
  expect(res.ok && Date.now() - started < 2000, `status ${res.status}, ${Date.now() - started} ms`);
});

console.log(failed ? `\n${failed} check(s) failed` : '\nAll checks passed');
process.exit(failed ? 1 : 0);
EOF_SCRIPTS_SMOKE_CHECK_MJS

cat > test/ops.test.js <<'EOF_TEST_OPS_TEST_JS'
// npm test. Needs src/logger.js, src/health.js and src/request-id.js wired into createApp (see RELEASE_STEPS.md).
const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const { redact, createLogger, requestLogger } = require('../src/logger');
const { healthRouter } = require('../src/health');
const { requestId } = require('../src/request-id');
const { createApp } = require('../src/app');
const { openDb, seed } = require('../src/db');
const records = require('../data/internships.json').internships;

// Starts an app on a free port and closes it when the test ends, even if an assertion fails.
async function serve(t, app) {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  return `http://127.0.0.1:${server.address().port}`;
}

test('redact hides sensitive keys at any depth and keeps the input unchanged', () => {
  const input = { user: { email: 'a@example.com', password: 'x', id: 7 }, headers: { authorization: 'Bearer t' },
    items: [{ token: 'abc', ok: true }], path: '/api/internships' };
  const copy = structuredClone(input);
  const out = redact(input);
  assert.deepEqual(out, { user: { email: '[redacted]', password: '[redacted]', id: 7 }, headers: { authorization: '[redacted]' },
    items: [{ token: '[redacted]', ok: true }], path: '/api/internships' });
  assert.deepEqual(input, copy);
  assert.equal(redact(null), null);
  assert.equal(redact('text'), 'text');
});

test('logger writes one JSON line per event and respects the level', () => {
  const lines = [];
  const log = createLogger({ write: (l) => lines.push(l), level: 'info', now: () => '2026-12-01T09:00:00.000Z' });
  log.debug('hidden');
  log.info('saved', { internship_id: 'INT-101', applicant_email: 'a@example.com' });
  assert.equal(lines.length, 1);
  assert.deepEqual(JSON.parse(lines[0]), { time: '2026-12-01T09:00:00.000Z', level: 'info', msg: 'saved', internship_id: 'INT-101', applicant_email: '[redacted]' });
});

test('request logger records path without the query string, status and duration', async (t) => {
  const lines = [];
  const app = express();
  app.use(requestId());
  app.use(requestLogger(createLogger({ write: (l) => lines.push(JSON.parse(l)) })));
  app.get('/x', (req, res) => res.status(201).send('ok'));
  const base = await serve(t, app);
  await fetch(`${base}/x?email=a@example.com`);
  const entry = lines.find((l) => l.msg === 'request');
  assert.equal(entry.path, '/x');
  assert.equal(entry.status, 201);
  assert.equal(typeof entry.duration_ms, 'number');
  assert.ok(entry.request_id);
  assert.ok(!JSON.stringify(lines).includes('a@example.com'));
});

test('health and ready', async (t) => {
  const db = openDb(':memory:');
  const app = express();
  app.use(healthRouter(db, { version: '1.2.3' }));
  const broken = express();
  broken.use(healthRouter({ prepare() { throw new Error('disk gone'); } }));
  const a = await serve(t, app);
  const b = await serve(t, broken);
  const health = await (await fetch(`${a}/health`)).json();
  assert.equal(health.status, 'ok');
  assert.equal(health.data.version, '1.2.3');
  assert.equal((await fetch(`${a}/ready`)).status, 200);
  const notReady = await fetch(`${b}/ready`);
  assert.equal(notReady.status, 503);
  assert.equal((await notReady.json()).error.code, 'NOT_READY');
  assert.ok(!(await fetch(`${b}/ready`).then((r) => r.text())).includes('disk gone'), 'no internal details in the answer');
});

test('the real app exposes /api/health, /api/ready and X-Request-Id', async (t) => {
  const db = openDb(':memory:');
  seed(db, records);
  const base = await serve(t, createApp(db, { logger: createLogger({ write: () => {} }) }));
  const res = await fetch(`${base}/api/ready`);
  assert.equal(res.status, 200);
  assert.ok(res.headers.get('x-request-id'));
  const kept = await fetch(`${base}/api/health`, { headers: { 'x-request-id': 'trace-12345678' } });
  assert.equal(kept.headers.get('x-request-id'), 'trace-12345678');
  const unsafe = await fetch(`${base}/api/health`, { headers: { 'x-request-id': '<script>' } });
  assert.notEqual(unsafe.headers.get('x-request-id'), '<script>');
});
EOF_TEST_OPS_TEST_JS

cat > test/security.test.js <<'EOF_TEST_SECURITY_TEST_JS'
// npm test. Needs your Task 2 API plus the steps in INTEGRATION_STEPS.md.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { createLogger } = require('../src/logger');
const { openDb, seed } = require('../src/db');
const { validateApplication, isSafeUrl } = require('../shared/validate-application');
const { fetchJson } = require('../public/fetch-json');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start(options) {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db, { logger: createLogger({ write: () => {} }), ...options }).listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
}
test.afterEach(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  server = null;
});

const apply = (id, body) => fetch(`${base}/api/internships/${id}/applications`, {
  method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
});
const GOOD = { name: 'Riya Kulkarni', email: 'riya.k@example.com', portfolio_url: 'https://example.com/riya', message: 'I build small web apps.' };

test('shared rules: names, emails and URLs', () => {
  assert.equal(validateApplication(GOOD).ok, true);
  assert.equal(validateApplication({ ...GOOD, name: '  R ' }).errors.name !== undefined, true);
  assert.equal(validateApplication({ ...GOOD, email: 'riya@' }).ok, false);
  assert.equal(validateApplication({ ...GOOD, portfolio_url: '' }).ok, true, 'the link is optional');
  assert.equal(validateApplication({ ...GOOD, message: 'x'.repeat(1001) }).ok, false);
  assert.equal(validateApplication({ ...GOOD, name: '  Riya  ' }).clean.name, 'Riya');
  for (const bad of ['javascript:alert(1)', 'data:text/html,hi', 'ftp://example.com/x', 'not a url']) assert.equal(isSafeUrl(bad), false, bad);
  assert.equal(isSafeUrl('https://example.com/me'), true);
});

test('security headers on every response', async () => {
  await start();
  const res = await fetch(`${base}/api/internships`);
  const csp = res.headers.get('content-security-policy') || '';
  assert.match(csp, /default-src 'self'/);
  assert.ok(/frame-ancestors 'none'/.test(csp) || res.headers.get('x-frame-options') === 'DENY');
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.ok(res.headers.get('referrer-policy'));
  assert.equal(res.headers.get('x-powered-by'), null);
});

test('a good application is saved (201)', async () => {
  await start();
  const res = await apply('INT-101', GOOD);
  assert.equal(res.status, 201);
  const body = await res.json();
  assert.equal(body.status, 'ok');
  assert.equal(body.data.internship_id, 'INT-101');
});

test('bad applications are refused with field details (400)', async () => {
  await start();
  for (const [body, field] of [[{ ...GOOD, name: '' }, 'name'], [{ ...GOOD, email: 'not-an-email' }, 'email'],
    [{ ...GOOD, portfolio_url: 'javascript:alert(1)' }, 'portfolio_url']]) {
    const res = await apply('INT-101', body);
    assert.equal(res.status, 400, field);
    const json = await res.json();
    assert.ok(json.error.details.some((d) => d.field === field), field);
  }
});

test('duplicates (any letter case) and closed internships are 409; unknown is 404', async () => {
  await start();
  assert.equal((await apply('INT-102', GOOD)).status, 201);
  const dup = await apply('INT-102', { ...GOOD, email: GOOD.email.toUpperCase() });
  assert.equal(dup.status, 409);
  assert.equal((await dup.json()).error.code, 'DUPLICATE_APPLICATION');
  const closed = await apply('INT-108', GOOD);
  assert.equal(closed.status, 409);
  assert.equal((await closed.json()).error.code, 'APPLICATIONS_CLOSED');
  assert.equal((await apply('INT-999', GOOD)).status, 404);
});

test('rate limit answers 429 with Retry-After', async () => {
  await start({ applyLimit: { windowMs: 60_000, max: 3 } });
  const codes = [];
  for (let i = 0; i < 4; i += 1) codes.push((await apply('INT-103', { ...GOOD, email: `p${i}@example.com` })).status);
  assert.deepEqual(codes.slice(0, 3), [201, 201, 201]);
  assert.equal(codes[3], 429);
  const again = await apply('INT-103', { ...GOOD, email: 'p9@example.com' });
  assert.ok(Number(again.headers.get('retry-after')) > 0);
});

test('search input cannot change the SQL', async () => {
  await start();
  const res = await fetch(`${base}/api/internships?q=${encodeURIComponent("' OR 1=1 --")}`);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).pagination.total, 0);
  assert.equal((await (await fetch(`${base}/api/internships`)).json()).pagination.total, 24);
});

test('logs never contain the applicant\'s details', async () => {
  const lines = [];
  await start({ logger: createLogger({ write: (line) => lines.push(line) }) });
  const saved = {};
  for (const m of ['log', 'info', 'warn', 'error']) {
    saved[m] = console[m];
    console[m] = (...args) => lines.push(args.map(String).join(' '));
  }
  try {
    await apply('INT-104', GOOD);
    await apply('INT-104', { ...GOOD, email: 'bad' });
  } finally {
    Object.assign(console, saved);
  }
  const all = lines.join('\n');
  for (const secret of [GOOD.email, GOOD.name, GOOD.portfolio_url, GOOD.message]) assert.ok(!all.includes(secret), `log contains ${secret}`);
});

test('fetchJson retries 5xx and network errors, but not 4xx', async () => {
  let calls = 0;
  const flaky = async () => { calls += 1; return calls < 3 ? { ok: false, status: 503, json: async () => null } : { ok: true, status: 200, json: async () => ({ status: 'ok' }) }; };
  assert.deepEqual(await fetchJson('/x', { fetchImpl: flaky, delayMs: 1 }), { status: 200, body: { status: 'ok' } });
  assert.equal(calls, 3);
  calls = 0;
  const notFound = async () => { calls += 1; return { ok: false, status: 404, json: async () => ({ status: 'error' }) }; };
  assert.equal((await fetchJson('/x', { fetchImpl: notFound, delayMs: 1 })).status, 404);
  assert.equal(calls, 1);
  const down = async () => { throw new TypeError('fetch failed'); };
  await assert.rejects(fetchJson('/x', { fetchImpl: down, delayMs: 1, retries: 2 }));
});
EOF_TEST_SECURITY_TEST_JS

cat > test/internships.test.js <<'EOF_TEST_INTERNSHIPS_TEST_JS'
// Task 2 checks (list, detail, create, update, delete) on the new response format.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { createLogger } = require('../src/logger');
const { openDb, seed } = require('../src/db');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start() {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db, { logger: createLogger({ write: () => {} }) }).listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
}
test.afterEach(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  server = null;
});

const call = async (method, path, body) => {
  const res = await fetch(`${base}${path}`, {
    method,
    headers: { 'content-type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, json: await res.json() };
};
const NEW = { title: 'Test Intern', domain: 'UI/UX', mode: 'Remote', location: 'India', skills: ['Figma'], openings: 2 };

test('list uses the envelope and paginates', async () => {
  await start();
  const { status, json } = await call('GET', '/api/internships?page=2&pageSize=10');
  assert.equal(status, 200);
  assert.equal(json.status, 'ok');
  assert.equal(json.data.length, 10);
  assert.deepEqual(json.pagination, { page: 2, pageSize: 10, total: 24, totalPages: 3 });
});

test('filters and search', async () => {
  await start();
  const remote = await call('GET', '/api/internships?mode=Remote&pageSize=50');
  assert.ok(remote.json.data.length > 0 && remote.json.data.every((r) => r.mode === 'Remote'));
  const search = await call('GET', '/api/internships?q=figma&pageSize=50');
  assert.ok(search.json.data.length > 0);
  const none = await call('GET', '/api/internships?q=zzz');
  assert.equal(none.json.pagination.total, 0);
});

test('detail and not found', async () => {
  await start();
  const ok = await call('GET', '/api/internships/INT-102');
  assert.equal(ok.status, 200);
  assert.equal(ok.json.data.title, 'API Engineering Intern');
  assert.deepEqual(ok.json.data.skills, ['Node.js', 'SQL', 'Testing']);
  const missing = await call('GET', '/api/internships/INT-999');
  assert.equal(missing.status, 404);
  assert.equal(missing.json.error.code, 'NOT_FOUND');
});

test('create, update and delete', async () => {
  await start();
  const created = await call('POST', '/api/internships', NEW);
  assert.equal(created.status, 201);
  const id = created.json.data.id;
  assert.equal(id, 'INT-125');

  const updated = await call('PUT', `/api/internships/${id}`, { openings: 5 });
  assert.equal(updated.status, 200);
  assert.equal(updated.json.data.openings, 5);

  assert.equal((await call('DELETE', `/api/internships/${id}`)).status, 200);
  assert.equal((await call('DELETE', `/api/internships/${id}`)).status, 404);
});

test('invalid internships are refused with details', async () => {
  await start();
  const bad = await call('POST', '/api/internships', { ...NEW, title: '' });
  assert.equal(bad.status, 400);
  assert.ok(bad.json.error.details.some((d) => d.field === 'title'));
  assert.equal((await call('POST', '/api/internships', { ...NEW, mode: 'Anywhere' })).status, 400);
  assert.equal((await call('PUT', '/api/internships/INT-101', { openings: -1 })).status, 400);
  assert.equal((await call('PUT', '/api/internships/INT-999', { openings: 1 })).status, 404);
});

test('malformed JSON gives 400 and unknown routes give 404', async () => {
  await start();
  const res = await fetch(`${base}/api/internships`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: '{bad json',
  });
  assert.equal(res.status, 400);
  assert.equal((await fetch(`${base}/nope`)).status, 404);
});
EOF_TEST_INTERNSHIPS_TEST_JS

cat > public/index.html <<'EOF_PUBLIC_INDEX_HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Internships | Tarang Learning Collective</title>
  <meta name="description" content="Browse internships by domain and work mode, read the details and apply online.">
  <meta name="theme-color" content="#1d4ed8">
  <link rel="icon" href="favicon.svg" type="image/svg+xml">
  <link rel="stylesheet" href="styles.css">
</head>
<body>
  <main>
    <h1>Internships</h1>

    <form id="filters" class="filters" role="search" aria-label="Search internships">
      <div class="field">
        <label for="q">Search</label>
        <input id="q" name="q" type="search" placeholder="Title, skill or city" autocomplete="off">
      </div>
      <div class="field">
        <label for="domain">Domain</label>
        <select id="domain" name="domain">
          <option value="">All domains</option>
          <option>Full Stack Development</option>
          <option>UI/UX</option>
          <option>Data Analytics</option>
          <option>Cyber Security</option>
        </select>
      </div>
      <div class="field">
        <label for="mode">Work mode</label>
        <select id="mode" name="mode">
          <option value="">Any mode</option>
          <option>Remote</option>
          <option>Hybrid</option>
          <option>On-site</option>
        </select>
      </div>
      <div class="actions">
        <button type="submit">Search</button>
        <button type="button" id="clear">Clear</button>
      </div>
    </form>

    <p id="status" role="status" aria-live="polite"></p>
    <ul id="list" class="cards" aria-busy="false"></ul>
    <p><button id="more" type="button" hidden>Load more</button></p>

    <dialog id="details" aria-labelledby="details-title">
      <h2 id="details-title">Internship details</h2>
      <dl id="details-list" class="details"></dl>
      <div class="actions">
        <button type="button" id="details-apply" class="primary">Apply</button>
        <button type="button" id="details-close">Close</button>
      </div>
    </dialog>

    <dialog id="apply" aria-labelledby="apply-title">
      <form id="apply-form" method="dialog" novalidate>
        <h2 id="apply-title">Apply</h2>
        <input type="hidden" name="internship_id">
        <div class="field">
          <label for="name">Full name</label>
          <input id="name" name="name" autocomplete="name" required aria-describedby="name-error">
          <p id="name-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="email">Email</label>
          <input id="email" name="email" type="email" autocomplete="email" required aria-describedby="email-error">
          <p id="email-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="portfolio_url">Portfolio link (optional)</label>
          <input id="portfolio_url" name="portfolio_url" type="url" placeholder="https://" aria-describedby="portfolio_url-error">
          <p id="portfolio_url-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="message">Why this internship? (optional, up to 1000 characters)</label>
          <textarea id="message" name="message" rows="4" maxlength="1000" aria-describedby="message-error"></textarea>
          <p id="message-error" class="error" hidden></p>
        </div>
        <p id="form-status" role="alert"></p>
        <div class="actions">
          <button type="submit" id="send">Send application</button>
          <button type="button" id="cancel">Cancel</button>
        </div>
      </form>
    </dialog>
  </main>
  <script src="validate-application.js"></script>
  <script src="fetch-json.js"></script>
  <script src="board.js"></script>
</body>
</html>
EOF_PUBLIC_INDEX_HTML

cat > public/board.js <<'EOF_PUBLIC_BOARD_JS'
/* Front end wired to the API. Served by Express (express.static('public')) so the page and
   the API share one origin and no CORS setup is needed. All text from the API goes in with
   textContent, never innerHTML. */
'use strict';

const API = '/api/internships';
const PAGE_SIZE = 10;
const els = {
  filters: document.getElementById('filters'),
  status: document.getElementById('status'),
  list: document.getElementById('list'),
  more: document.getElementById('more'),
  dialog: document.getElementById('apply'),
  details: document.getElementById('details'),
  detailsTitle: document.getElementById('details-title'),
  detailsList: document.getElementById('details-list'),
  detailsApply: document.getElementById('details-apply'),
  title: document.getElementById('apply-title'),
  form: document.getElementById('apply-form'),
  formStatus: document.getElementById('form-status'),
  send: document.getElementById('send'),
};
const FIELDS = ['name', 'email', 'portfolio_url', 'message'];
let page = 1;
let shown = 0;
let requestId = 0;
let lastTrigger = null;

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function currentQuery(n) {
  const params = new URLSearchParams({ page: String(n), pageSize: String(PAGE_SIZE) });
  for (const key of ['q', 'domain', 'mode']) {
    const value = els.filters.elements[key].value.trim();
    if (value) params.set(key, value);
  }
  return params.toString();
}

function renderCard(item) {
  const card = el('li', undefined, 'card');
  card.appendChild(el('h2', item.title));
  card.appendChild(el('p', `${item.domain} · ${item.mode} · ${item.location}`));
  card.appendChild(el('p', `Skills: ${item.skills.join(', ')}`));
  card.appendChild(el('p', `Openings: ${item.openings}`));

  const actions = el('div', undefined, 'actions');

  const detailsButton = el('button', 'Details');
  detailsButton.type = 'button';
  detailsButton.setAttribute('aria-label', `Details for ${item.title}`);
  detailsButton.addEventListener('click', () => openDetails(item, detailsButton));
  actions.appendChild(detailsButton);

  const applyButton = el('button', item.applications_open ? 'Apply' : 'Applications closed', 'primary');
  applyButton.type = 'button';
  applyButton.setAttribute('aria-label', `${item.applications_open ? 'Apply to' : 'Applications closed for'} ${item.title}`);
  applyButton.disabled = !item.applications_open;
  applyButton.addEventListener('click', () => openApply(item, applyButton));
  actions.appendChild(applyButton);

  card.appendChild(actions);
  return card;
}

function showError(n) {
  els.status.textContent = 'We could not load internships. ';
  const retry = el('button', 'Retry');
  retry.type = 'button';
  retry.addEventListener('click', () => loadPage(n));
  els.status.appendChild(retry);
}

async function loadPage(n) {
  const mine = ++requestId;
  const hadFocusOnMore = document.activeElement === els.more;
  const before = els.list.querySelectorAll('.card').length;
  els.list.setAttribute('aria-busy', 'true');
  els.status.textContent = 'Loading internships...';
  els.more.hidden = true;
  try {
    const { status, body } = await Net.fetchJson(`${API}?${currentQuery(n)}`);
    if (mine !== requestId) return; // a newer request replaced this one
    if (status !== 200) throw new Error(body?.error?.message || `HTTP ${status}`);

    if (n === 1) { els.list.replaceChildren(); shown = 0; }
    const { data, pagination } = body;
    for (const item of data) els.list.appendChild(renderCard(item));
    shown += data.length;
    page = n;

    if (pagination.total === 0) {
      const empty = el('li', 'No internships match your search. ', 'empty');
      const back = el('button', 'Show all internships');
      back.type = 'button';
      back.addEventListener('click', () => { els.filters.reset(); loadPage(1); });
      empty.appendChild(back);
      els.list.appendChild(empty);
      els.status.textContent = '';
    } else {
      els.status.textContent = `Showing ${shown} of ${pagination.total}`;
    }
    els.more.hidden = page >= pagination.totalPages;
    // Keyboard users: the button they pressed may now be hidden, so move focus to the first new card.
    if (hadFocusOnMore && n > 1) {
      const firstNew = els.list.querySelectorAll('.card')[before];
      if (firstNew) firstNew.querySelector('button').focus();
    }
  } catch (error) {
    if (mine !== requestId) return;
    showError(n);
  } finally {
    if (mine === requestId) els.list.setAttribute('aria-busy', 'false');
  }
}

function showFieldErrors(errors) {
  for (const field of FIELDS) {
    const p = document.getElementById(`${field}-error`);
    const input = document.getElementById(field);
    p.hidden = !errors[field];
    p.textContent = errors[field] || '';
    input.setAttribute('aria-invalid', errors[field] ? 'true' : 'false');
  }
}

function focusFirstError(errors) {
  const first = FIELDS.find((field) => errors[field]);
  if (first) document.getElementById(first).focus();
}

function openApply(item, trigger) {
  lastTrigger = trigger;
  els.form.reset();
  showFieldErrors({});
  els.formStatus.textContent = '';
  els.form.elements.internship_id.value = item.id;
  els.title.textContent = `Apply: ${item.title}`;
  els.dialog.showModal();
}

els.form.addEventListener('submit', async (event) => {
  event.preventDefault();
  const data = Object.fromEntries(new FormData(els.form));
  const check = ApplyRules.validateApplication(data);
  showFieldErrors(check.errors);
  els.formStatus.textContent = '';
  if (!check.ok) { focusFirstError(check.errors); return; }

  els.send.disabled = true; // no double submits
  try {
    const payload = {
      name: check.clean.name,
      email: check.clean.email,
      portfolio_url: check.clean.portfolio_url,
      message: check.clean.message,
    };
    // retries: 0 so one click can never send two applications
    const { status, body } = await Net.fetchJson(`${API}/${encodeURIComponent(data.internship_id)}/applications`, {
      retries: 0,
      init: { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) },
    });
    if (status === 201) {
      els.dialog.close();
      els.status.textContent = 'Application sent. Thank you!';
    } else if (status === 400 && body?.error?.details) {
      const errors = {};
      for (const d of body.error.details) errors[d.field] = d.message;
      showFieldErrors(errors);
      focusFirstError(errors);
    } else {
      els.formStatus.textContent = body?.error?.message || 'Something went wrong. Please try again.';
    }
  } catch (error) {
    els.formStatus.textContent = 'Please try again.';
  } finally {
    els.send.disabled = false;
  }
});

function openDetails(item, trigger) {
  lastTrigger = trigger;
  els.detailsTitle.textContent = item.title;
  els.detailsList.replaceChildren();
  const rows = [
    ['Domain', item.domain],
    ['Work mode', item.mode],
    ['Location', item.location],
    ['Skills', item.skills.join(', ')],
    ['Openings', String(item.openings)],
    ['Applications', item.applications_open ? 'Open' : 'Closed'],
  ];
  for (const [label, value] of rows) {
    els.detailsList.appendChild(el('dt', label));
    els.detailsList.appendChild(el('dd', value));
  }
  els.detailsApply.disabled = !item.applications_open;
  els.detailsApply.onclick = () => { els.details.close(); openApply(item, trigger); };
  els.details.showModal();
}

// After a dialog closes, give focus back to the button that opened it (unless another dialog is open).
function restoreFocus() {
  if (document.querySelector('dialog[open]')) return;
  if (lastTrigger) lastTrigger.focus();
}

document.getElementById('cancel').addEventListener('click', () => els.dialog.close());
document.getElementById('details-close').addEventListener('click', () => els.details.close());
els.dialog.addEventListener('close', restoreFocus);
els.details.addEventListener('close', restoreFocus);
els.filters.addEventListener('submit', (event) => { event.preventDefault(); loadPage(1); });
document.getElementById('clear').addEventListener('click', () => { els.filters.reset(); loadPage(1); });
els.more.addEventListener('click', () => loadPage(page + 1));
loadPage(1);
EOF_PUBLIC_BOARD_JS

cat > public/styles.css <<'EOF_PUBLIC_STYLES_CSS'
:root { --ink: #1c2333; --muted: #4a5568; --line: #d5dbe6; --accent: #1d4ed8; --bg: #f7f8fb; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.5 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
main { width: min(860px, calc(100% - 24px)); margin: 20px auto 48px; }
h1 { margin: 0 0 14px; font-size: 1.8rem; }
h2 { margin: 0 0 6px; font-size: 1.1rem; overflow-wrap: anywhere; }

.filters { display: grid; gap: 10px; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); align-items: end; margin-bottom: 14px; }
.field { display: grid; gap: 4px; margin-bottom: 10px; }
.filters .field { margin-bottom: 0; }
label { font-weight: 600; font-size: .92rem; }
input, select, textarea { width: 100%; padding: 9px 10px; border: 1px solid #8792a8; border-radius: 8px; font: inherit; background: #fff; color: inherit; }
button { padding: 9px 14px; border: 1px solid var(--accent); border-radius: 8px; background: var(--accent); color: #fff; font: inherit; font-weight: 600; cursor: pointer; }
button[type="button"] { background: #fff; color: var(--accent); }
.actions { display: flex; gap: 8px; flex-wrap: wrap; }
:focus-visible { outline: 3px solid #f59e0b; outline-offset: 2px; }

.cards { list-style: none; margin: 0; padding: 0; display: grid; gap: 12px; }
.card { background: #fff; border: 1px solid var(--line); border-radius: 12px; padding: 14px; }
.card p { margin: 2px 0; color: var(--muted); overflow-wrap: anywhere; }
.card button { margin-top: 10px; }
.empty { background: #fff; border: 1px dashed var(--line); border-radius: 12px; padding: 18px; }

dialog { width: min(520px, calc(100% - 24px)); border: 1px solid var(--line); border-radius: 14px; padding: 16px; }
dialog::backdrop { background: rgba(15, 23, 42, .5); }
textarea { resize: vertical; }

/* Errors */
.error { color: #b42318; margin: 4px 0 0; }
[aria-invalid="true"] { border-color: #b42318; }
#form-status { color: #b42318; margin: 4px 0 10px; }
button[disabled] { opacity: .6; cursor: progress; }

/* Cards with two actions, and the details dialog */
.card .actions { margin-top: 10px; }
.card .actions button { margin-top: 0; }
button[type="button"].primary { background: var(--accent); color: #fff; }
button[disabled].primary { background: #64748b; border-color: #64748b; }
.details { display: grid; grid-template-columns: auto 1fr; gap: 6px 14px; margin: 0 0 14px; }
.details dt { font-weight: 600; }
.details dd { margin: 0; color: var(--muted); overflow-wrap: anywhere; }
EOF_PUBLIC_STYLES_CSS

cat > public/favicon.svg <<'EOF_PUBLIC_FAVICON_SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="7" fill="#1d4ed8"/><path d="M11 8h10v3h-3.5v10H21v3H11v-3h3.5V11H11z" fill="#fff"/></svg>
EOF_PUBLIC_FAVICON_SVG

echo ""
echo "Done. Wrote 18 files."
echo "Next:  npm test"
