const express = require('express');
const cors = require('cors');
const Database = require('better-sqlite3');
const path = require('path');
const seed = require('./seed.json');

const PORT = process.env.PORT || 3000;
const DB_PATH = process.env.DB_PATH || path.join(__dirname, 'data.db');

const app = express();
app.use(cors());
app.use(express.json({ limit: '100kb' }));

// Logger: method, path, status only. Never log bodies (no applicant data).
app.use((req, res, next) => {
  res.on('finish', () => {
    console.log(`${req.method} ${req.path} -> ${res.statusCode}`);
  });
  next();
});

// ---------- Database ----------
const db = new Database(DB_PATH);
db.exec(`
  CREATE TABLE IF NOT EXISTS internships (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    domain TEXT NOT NULL,
    mode TEXT NOT NULL,
    location TEXT NOT NULL,
    skills TEXT NOT NULL DEFAULT '[]',
    openings INTEGER NOT NULL DEFAULT 1
  );
  CREATE TABLE IF NOT EXISTS applications (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    internship_id TEXT NOT NULL REFERENCES internships(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    email TEXT NOT NULL,
    portfolio_url TEXT,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (internship_id, email)
  );
`);

function seedIfEmpty() {
  const { c } = db.prepare('SELECT COUNT(*) AS c FROM internships').get();
  if (c > 0) return;
  const ins = db.prepare(
    'INSERT INTO internships (id,title,domain,mode,location,skills,openings) VALUES (?,?,?,?,?,?,?)'
  );
  const tx = db.transaction((rows) => {
    rows.forEach((r) =>
      ins.run(r.id, r.title, r.domain, r.mode, r.location, JSON.stringify(r.skills), r.openings)
    );
  });
  tx(seed.internships);
  console.log(`Seeded ${seed.internships.length} internships`);
}
seedIfEmpty();

// ---------- Helpers ----------
const MODES = ['Remote', 'Hybrid', 'On-site'];

const ok = (res, data, extra = {}, code = 200) =>
  res.status(code).json({ status: 'success', data, ...extra });
const fail = (res, code, message, details) =>
  res.status(code).json({ status: 'error', message, ...(details ? { details } : {}) });

const toRecord = (row) => ({ ...row, skills: JSON.parse(row.skills) });

function validateInternship(body, partial = false) {
  const errors = [];
  const has = (k) => body[k] !== undefined;
  const str = (k) => typeof body[k] === 'string' && body[k].trim().length > 0;

  for (const k of ['title', 'domain', 'location']) {
    if (!partial || has(k)) if (!str(k)) errors.push(`${k} is required`);
  }
  if (!partial || has('mode')) {
    if (!MODES.includes(body.mode)) errors.push(`mode must be one of: ${MODES.join(', ')}`);
  }
  if (!partial || has('skills')) {
    if (!Array.isArray(body.skills) || !body.skills.every((s) => typeof s === 'string' && s.trim()))
      errors.push('skills must be an array of non-empty strings');
  }
  if (!partial || has('openings')) {
    if (!Number.isInteger(body.openings) || body.openings < 0)
      errors.push('openings must be a non-negative integer');
  }
  return errors;
}

function isSafeUrl(value) {
  try {
    const u = new URL(value);
    return u.protocol === 'http:' || u.protocol === 'https:';
  } catch {
    return false;
  }
}
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

// ---------- Routes ----------
app.get('/health', (req, res) => ok(res, { uptime: process.uptime() }));

// List with search, filters, pagination
app.get('/api/internships', (req, res) => {
  const page = Math.max(parseInt(req.query.page, 10) || 1, 1);
  const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 10, 1), 50);

  const where = [];
  const params = [];
  if (req.query.domain) { where.push('domain = ?'); params.push(req.query.domain); }
  if (req.query.mode) { where.push('mode = ?'); params.push(req.query.mode); }
  if (req.query.search) {
    where.push('(title LIKE ? OR location LIKE ? OR skills LIKE ?)');
    const q = `%${req.query.search}%`;
    params.push(q, q, q);
  }
  const clause = where.length ? `WHERE ${where.join(' AND ')}` : '';

  const { total } = db.prepare(`SELECT COUNT(*) AS total FROM internships ${clause}`).get(...params);
  const rows = db
    .prepare(`SELECT * FROM internships ${clause} ORDER BY id LIMIT ? OFFSET ?`)
    .all(...params, limit, (page - 1) * limit);

  ok(res, rows.map(toRecord), {
    pagination: { page, limit, total, totalPages: Math.max(Math.ceil(total / limit), 1) },
  });
});

// Detail
app.get('/api/internships/:id', (req, res) => {
  const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
  if (!row) return fail(res, 404, 'Internship not found');
  ok(res, toRecord(row));
});

// Create
app.post('/api/internships', (req, res) => {
  const body = req.body || {};
  const errors = validateInternship(body);
  if (body.id !== undefined && !/^INT-\d+$/.test(String(body.id))) errors.push('id must look like INT-106');
  if (errors.length) return fail(res, 400, 'Validation failed', errors);

  let id = body.id;
  if (!id) {
    const last = db.prepare("SELECT id FROM internships ORDER BY CAST(SUBSTR(id,5) AS INTEGER) DESC LIMIT 1").get();
    const n = last ? parseInt(last.id.slice(4), 10) + 1 : 101;
    id = `INT-${n}`;
  }
  if (db.prepare('SELECT 1 FROM internships WHERE id = ?').get(id))
    return fail(res, 409, 'An internship with this id already exists');

  db.prepare(
    'INSERT INTO internships (id,title,domain,mode,location,skills,openings) VALUES (?,?,?,?,?,?,?)'
  ).run(id, body.title.trim(), body.domain.trim(), body.mode, body.location.trim(), JSON.stringify(body.skills), body.openings);

  const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(id);
  ok(res, toRecord(row), {}, 201);
});

// Update (full or partial)
app.put('/api/internships/:id', (req, res) => {
  const existing = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
  if (!existing) return fail(res, 404, 'Internship not found');

  const body = req.body || {};
  const errors = validateInternship(body, true);
  if (errors.length) return fail(res, 400, 'Validation failed', errors);

  const cur = toRecord(existing);
  const next = {
    title: body.title !== undefined ? body.title.trim() : cur.title,
    domain: body.domain !== undefined ? body.domain.trim() : cur.domain,
    mode: body.mode !== undefined ? body.mode : cur.mode,
    location: body.location !== undefined ? body.location.trim() : cur.location,
    skills: body.skills !== undefined ? body.skills : cur.skills,
    openings: body.openings !== undefined ? body.openings : cur.openings,
  };
  db.prepare(
    'UPDATE internships SET title=?, domain=?, mode=?, location=?, skills=?, openings=? WHERE id=?'
  ).run(next.title, next.domain, next.mode, next.location, JSON.stringify(next.skills), next.openings, req.params.id);

  ok(res, { id: req.params.id, ...next });
});

// Delete
app.delete('/api/internships/:id', (req, res) => {
  const result = db.prepare('DELETE FROM internships WHERE id = ?').run(req.params.id);
  if (result.changes === 0) return fail(res, 404, 'Internship not found');
  ok(res, { id: req.params.id, deleted: true });
});

// Submit application
app.post('/api/applications', (req, res) => {
  const body = req.body || {};
  const errors = [];
  const name = typeof body.name === 'string' ? body.name.trim() : '';
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';

  if (!name) errors.push('name is required');
  if (!EMAIL_RE.test(email)) errors.push('email is invalid');
  if (typeof body.internship_id !== 'string' || !body.internship_id) errors.push('internship_id is required');
  if (body.portfolio_url !== undefined && body.portfolio_url !== '' && !isSafeUrl(body.portfolio_url))
    errors.push('portfolio_url must be a valid http or https URL');
  if (errors.length) return fail(res, 400, 'Validation failed', errors);

  if (!db.prepare('SELECT 1 FROM internships WHERE id = ?').get(body.internship_id))
    return fail(res, 404, 'Internship not found');

  try {
    const info = db
      .prepare('INSERT INTO applications (internship_id,name,email,portfolio_url) VALUES (?,?,?,?)')
      .run(body.internship_id, name, email, body.portfolio_url || null);
    ok(res, { id: info.lastInsertRowid, internship_id: body.internship_id }, {}, 201);
  } catch (e) {
    if (String(e.code).startsWith('SQLITE_CONSTRAINT'))
      return fail(res, 409, 'You have already applied to this internship');
    throw e;
  }
});

// ---------- Errors ----------
app.use((req, res) => fail(res, 404, 'Route not found'));

app.use((err, req, res, next) => {
  if (err.type === 'entity.parse.failed') return fail(res, 400, 'Invalid JSON body');
  console.error('Unhandled error:', err.message); // message only, no request data
  fail(res, 500, 'Internal server error');
});

app.listen(PORT, () => console.log(`API running on port ${PORT}`));
