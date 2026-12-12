'use strict';
const { createApp } = require('./app');
const { openDb, seed } = require('./db');
const records = require('../data/internships.json').internships;

const PORT = process.env.PORT || 4000;
const db = openDb();
seed(db, records);

// TRUST_PROXY: set to 1 when deployed behind ONE proxy (Render, Railway, Fly). Leave empty locally.
const trustProxy = process.env.TRUST_PROXY ? Number(process.env.TRUST_PROXY) : undefined;

createApp(db, { trustProxy }).listen(PORT, () => console.log(`API running on port ${PORT}`));
