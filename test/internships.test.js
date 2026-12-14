// Task 2 checks (list, detail, create, update, delete) on the new response format.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { createLogger } = require('../src/logger');
const { openDb, seed } = require('../src/db');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start() {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db, { logger: createLogger({ write: () => {} }) }).listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
}
test.afterEach(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  server = null;
});

const call = async (method, path, body) => {
  const res = await fetch(`${base}${path}`, {
    method,
    headers: { 'content-type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, json: await res.json() };
};
const NEW = { title: 'Test Intern', domain: 'UI/UX', mode: 'Remote', location: 'India', skills: ['Figma'], openings: 2 };

test('list uses the envelope and paginates', async () => {
  await start();
  const { status, json } = await call('GET', '/api/internships?page=2&pageSize=10');
  assert.equal(status, 200);
  assert.equal(json.status, 'ok');
  assert.equal(json.data.length, 10);
  assert.deepEqual(json.pagination, { page: 2, pageSize: 10, total: 24, totalPages: 3 });
});

test('filters and search', async () => {
  await start();
  const remote = await call('GET', '/api/internships?mode=Remote&pageSize=50');
  assert.ok(remote.json.data.length > 0 && remote.json.data.every((r) => r.mode === 'Remote'));
  const search = await call('GET', '/api/internships?q=figma&pageSize=50');
  assert.ok(search.json.data.length > 0);
  const none = await call('GET', '/api/internships?q=zzz');
  assert.equal(none.json.pagination.total, 0);
});

test('detail and not found', async () => {
  await start();
  const ok = await call('GET', '/api/internships/INT-102');
  assert.equal(ok.status, 200);
  assert.equal(ok.json.data.title, 'API Engineering Intern');
  assert.deepEqual(ok.json.data.skills, ['Node.js', 'SQL', 'Testing']);
  const missing = await call('GET', '/api/internships/INT-999');
  assert.equal(missing.status, 404);
  assert.equal(missing.json.error.code, 'NOT_FOUND');
});

test('create, update and delete', async () => {
  await start();
  const created = await call('POST', '/api/internships', NEW);
  assert.equal(created.status, 201);
  const id = created.json.data.id;
  assert.equal(id, 'INT-125');

  const updated = await call('PUT', `/api/internships/${id}`, { openings: 5 });
  assert.equal(updated.status, 200);
  assert.equal(updated.json.data.openings, 5);

  assert.equal((await call('DELETE', `/api/internships/${id}`)).status, 200);
  assert.equal((await call('DELETE', `/api/internships/${id}`)).status, 404);
});

test('invalid internships are refused with details', async () => {
  await start();
  const bad = await call('POST', '/api/internships', { ...NEW, title: '' });
  assert.equal(bad.status, 400);
  assert.ok(bad.json.error.details.some((d) => d.field === 'title'));
  assert.equal((await call('POST', '/api/internships', { ...NEW, mode: 'Anywhere' })).status, 400);
  assert.equal((await call('PUT', '/api/internships/INT-101', { openings: -1 })).status, 400);
  assert.equal((await call('PUT', '/api/internships/INT-999', { openings: 1 })).status, 404);
});

test('malformed JSON gives 400 and unknown routes give 404', async () => {
  await start();
  const res = await fetch(`${base}/api/internships`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: '{bad json',
  });
  assert.equal(res.status, 400);
  assert.equal((await fetch(`${base}/nope`)).status, 404);
});
