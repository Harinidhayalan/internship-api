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
