'use strict';
// The envelope helpers from Task 2, in their own file so routers can share them.
// After this task, src/app.js can import them from here instead of defining them itself.
function ok(res, data, extra = {}, code = 200) {
  return res.status(code).json({ status: 'ok', data, ...extra });
}

function fail(res, code, errorCode, message, details) {
  const error = { code: errorCode, message };
  if (details) error.details = details;
  return res.status(code).json({ status: 'error', error });
}

module.exports = { ok, fail };
