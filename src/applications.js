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
