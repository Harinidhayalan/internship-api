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
