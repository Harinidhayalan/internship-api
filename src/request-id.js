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
