// npm test. Needs your Task 2 API plus the steps in INTEGRATION_STEPS.md.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { createLogger } = require('../src/logger');
const { openDb, seed } = require('../src/db');
const { validateApplication, isSafeUrl } = require('../shared/validate-application');
const { fetchJson } = require('../public/fetch-json');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start(options) {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db, { logger: createLogger({ write: () => {} }), ...options }).listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
}
test.afterEach(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  server = null;
});

const apply = (id, body) => fetch(`${base}/api/internships/${id}/applications`, {
  method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
});
const GOOD = { name: 'Riya Kulkarni', email: 'riya.k@example.com', portfolio_url: 'https://example.com/riya', message: 'I build small web apps.' };

test('shared rules: names, emails and URLs', () => {
  assert.equal(validateApplication(GOOD).ok, true);
  assert.equal(validateApplication({ ...GOOD, name: '  R ' }).errors.name !== undefined, true);
  assert.equal(validateApplication({ ...GOOD, email: 'riya@' }).ok, false);
  assert.equal(validateApplication({ ...GOOD, portfolio_url: '' }).ok, true, 'the link is optional');
  assert.equal(validateApplication({ ...GOOD, message: 'x'.repeat(1001) }).ok, false);
  assert.equal(validateApplication({ ...GOOD, name: '  Riya  ' }).clean.name, 'Riya');
  for (const bad of ['javascript:alert(1)', 'data:text/html,hi', 'ftp://example.com/x', 'not a url']) assert.equal(isSafeUrl(bad), false, bad);
  assert.equal(isSafeUrl('https://example.com/me'), true);
});

test('security headers on every response', async () => {
  await start();
  const res = await fetch(`${base}/api/internships`);
  const csp = res.headers.get('content-security-policy') || '';
  assert.match(csp, /default-src 'self'/);
  assert.ok(/frame-ancestors 'none'/.test(csp) || res.headers.get('x-frame-options') === 'DENY');
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.ok(res.headers.get('referrer-policy'));
  assert.equal(res.headers.get('x-powered-by'), null);
});

test('a good application is saved (201)', async () => {
  await start();
  const res = await apply('INT-101', GOOD);
  assert.equal(res.status, 201);
  const body = await res.json();
  assert.equal(body.status, 'ok');
  assert.equal(body.data.internship_id, 'INT-101');
});

test('bad applications are refused with field details (400)', async () => {
  await start();
  for (const [body, field] of [[{ ...GOOD, name: '' }, 'name'], [{ ...GOOD, email: 'not-an-email' }, 'email'],
    [{ ...GOOD, portfolio_url: 'javascript:alert(1)' }, 'portfolio_url']]) {
    const res = await apply('INT-101', body);
    assert.equal(res.status, 400, field);
    const json = await res.json();
    assert.ok(json.error.details.some((d) => d.field === field), field);
  }
});

test('duplicates (any letter case) and closed internships are 409; unknown is 404', async () => {
  await start();
  assert.equal((await apply('INT-102', GOOD)).status, 201);
  const dup = await apply('INT-102', { ...GOOD, email: GOOD.email.toUpperCase() });
  assert.equal(dup.status, 409);
  assert.equal((await dup.json()).error.code, 'DUPLICATE_APPLICATION');
  const closed = await apply('INT-108', GOOD);
  assert.equal(closed.status, 409);
  assert.equal((await closed.json()).error.code, 'APPLICATIONS_CLOSED');
  assert.equal((await apply('INT-999', GOOD)).status, 404);
});

test('rate limit answers 429 with Retry-After', async () => {
  await start({ applyLimit: { windowMs: 60_000, max: 3 } });
  const codes = [];
  for (let i = 0; i < 4; i += 1) codes.push((await apply('INT-103', { ...GOOD, email: `p${i}@example.com` })).status);
  assert.deepEqual(codes.slice(0, 3), [201, 201, 201]);
  assert.equal(codes[3], 429);
  const again = await apply('INT-103', { ...GOOD, email: 'p9@example.com' });
  assert.ok(Number(again.headers.get('retry-after')) > 0);
});

test('search input cannot change the SQL', async () => {
  await start();
  const res = await fetch(`${base}/api/internships?q=${encodeURIComponent("' OR 1=1 --")}`);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).pagination.total, 0);
  assert.equal((await (await fetch(`${base}/api/internships`)).json()).pagination.total, 24);
});

test('logs never contain the applicant\'s details', async () => {
  const lines = [];
  await start({ logger: createLogger({ write: (line) => lines.push(line) }) });
  const saved = {};
  for (const m of ['log', 'info', 'warn', 'error']) {
    saved[m] = console[m];
    console[m] = (...args) => lines.push(args.map(String).join(' '));
  }
  try {
    await apply('INT-104', GOOD);
    await apply('INT-104', { ...GOOD, email: 'bad' });
  } finally {
    Object.assign(console, saved);
  }
  const all = lines.join('\n');
  for (const secret of [GOOD.email, GOOD.name, GOOD.portfolio_url, GOOD.message]) assert.ok(!all.includes(secret), `log contains ${secret}`);
});

test('fetchJson retries 5xx and network errors, but not 4xx', async () => {
  let calls = 0;
  const flaky = async () => { calls += 1; return calls < 3 ? { ok: false, status: 503, json: async () => null } : { ok: true, status: 200, json: async () => ({ status: 'ok' }) }; };
  assert.deepEqual(await fetchJson('/x', { fetchImpl: flaky, delayMs: 1 }), { status: 200, body: { status: 'ok' } });
  assert.equal(calls, 3);
  calls = 0;
  const notFound = async () => { calls += 1; return { ok: false, status: 404, json: async () => ({ status: 'error' }) }; };
  assert.equal((await fetchJson('/x', { fetchImpl: notFound, delayMs: 1 })).status, 404);
  assert.equal(calls, 1);
  const down = async () => { throw new TypeError('fetch failed'); };
  await assert.rejects(fetchJson('/x', { fetchImpl: down, delayMs: 1, retries: 2 }));
});
