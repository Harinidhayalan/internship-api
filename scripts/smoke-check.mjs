// Smoke test for a deployed copy:  node scripts/smoke-check.mjs https://your-app.example.com
// Checks the health endpoints, one list call, one 404 and the security headers. Exit code 1 on any failure.
const base = (process.argv[2] || 'http://localhost:4000').replace(/\/$/, '');
let failed = 0;

async function check(name, fn) {
  const started = Date.now();
  try {
    await fn();
    console.log(`PASS  ${name}  (${Date.now() - started} ms)`);
  } catch (error) {
    failed += 1;
    console.log(`FAIL  ${name}: ${error.message}`);
  }
}

function expect(condition, message) { if (!condition) throw new Error(message); }

await check('GET /api/health is 200', async () => {
  const res = await fetch(`${base}/api/health`);
  expect(res.status === 200, `status ${res.status}`);
});
await check('GET /api/ready is 200', async () => {
  const res = await fetch(`${base}/api/ready`);
  expect(res.status === 200, `status ${res.status}`);
});
await check('list returns the envelope', async () => {
  const body = await (await fetch(`${base}/api/internships?pageSize=1`)).json();
  expect(body.status === 'ok' && Array.isArray(body.data) && body.pagination, 'bad envelope');
});
await check('unknown id is 404 with the error envelope', async () => {
  const res = await fetch(`${base}/api/internships/INT-999`);
  expect(res.status === 404 && (await res.json()).status === 'error', `status ${res.status}`);
});
await check('security headers present', async () => {
  const res = await fetch(`${base}/`);
  for (const h of ['content-security-policy', 'x-content-type-options', 'x-request-id']) expect(res.headers.get(h), `missing ${h}`);
  expect(!res.headers.get('x-powered-by'), 'x-powered-by is still sent');
});
await check('home page loads in under 2 seconds', async () => {
  const started = Date.now();
  const res = await fetch(`${base}/`);
  expect(res.ok && Date.now() - started < 2000, `status ${res.status}, ${Date.now() - started} ms`);
});

console.log(failed ? `\n${failed} check(s) failed` : '\nAll checks passed');
process.exit(failed ? 1 : 0);
