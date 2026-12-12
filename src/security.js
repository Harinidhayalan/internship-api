'use strict';
// Small, readable security middleware (no extra packages).
const { fail } = require('./app-helpers');

/**
 * Fixed-window rate limit per client IP.
 * options: { windowMs, max, now = Date.now }
 * Over the limit: 429 with a Retry-After header (seconds) and the error envelope, code RATE_LIMITED.
 */
function rateLimit({ windowMs, max, now = Date.now }) {
  const hits = new Map(); // ip -> { count, resetAt }
  let lastSweep = now();

  return function limiter(req, res, next) {
    const time = now();

    // Delete old entries now and then so the Map does not grow forever.
    if (time - lastSweep > windowMs) {
      for (const [key, entry] of hits) {
        if (entry.resetAt <= time) hits.delete(key);
      }
      lastSweep = time;
    }

    const key = req.ip || 'unknown';
    let entry = hits.get(key);
    if (!entry || entry.resetAt <= time) {
      entry = { count: 0, resetAt: time + windowMs };
      hits.set(key, entry);
    }
    entry.count += 1;

    if (entry.count > max) {
      const seconds = Math.max(1, Math.ceil((entry.resetAt - time) / 1000));
      res.set('Retry-After', String(seconds));
      return fail(res, 429, 'RATE_LIMITED', 'Too many applications. Please try again later.');
    }
    return next();
  };
}

/** Security headers for every response. */
function securityHeaders() {
  return function headers(req, res, next) {
    // Only our own files may load; no plugins; no framing.
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; img-src 'self' data:; object-src 'none'; base-uri 'self'; frame-ancestors 'none'"
    );
    res.setHeader('X-Content-Type-Options', 'nosniff'); // browser must not guess file types
    res.setHeader('Referrer-Policy', 'no-referrer'); // do not leak URLs to other sites
    res.setHeader('X-Frame-Options', 'DENY'); // older browsers; CSP frame-ancestors covers new ones
    res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
    next();
  };
}

module.exports = { rateLimit, securityHeaders };
