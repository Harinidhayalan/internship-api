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
