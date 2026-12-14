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
