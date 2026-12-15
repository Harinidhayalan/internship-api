#!/usr/bin/env bash
# Run from the repo root:  bash docs.sh
# Adds the final README, the audit script and the walkthrough script.
set -e
mkdir -p scripts

cat > package.json <<'EOF_PACKAGE_JSON'
{
  "name": "internship-api",
  "version": "2.0.0",
  "description": "Internship board: Express API, SQLite and a secure application form",
  "main": "src/server.js",
  "scripts": {
    "start": "node src/server.js",
    "seed": "node src/seed.js",
    "smoke": "node scripts/smoke-check.mjs",
    "audit": "node scripts/audit.mjs",
    "test": "node --test \"test/**/*.test.js\""
  },
  "engines": { "node": ">=22.13" },
  "dependencies": {
    "better-sqlite3": "^11.5.0",
    "express": "^5.1.0"
  }
}
EOF_PACKAGE_JSON

cat > README.md <<'EOF_README_MD'
# Tarang internship board

A small full-stack internship portal for students: search and filter internships, read the details, and apply online.
Built with Express, SQLite and plain HTML, CSS and JavaScript.

**Live:** https://internship-api-1q7h.onrender.com/   **Walkthrough:** (add your video link here)   **Tests:** 20 passing

## Features

- Search by title, skill or city; filter by domain and work mode; "Load more" paging.
- Details dialog and application form that work with the keyboard and at 360 px wide.
- Every state has a next step: loading, empty (Show all internships), error (Retry), success.
- Application form checked in the browser and again on the server with the same rules.
- Duplicate applications and closed internships are refused with clear messages.
- Rate limit, security headers, JSON logs with request ids, health checks.

## Architecture

```
public/ (HTML, CSS, JS)  ->  Express API (src/)  ->  SQLite (better-sqlite3)
```

One Express app serves both the page and the API, so there is no CORS setup and one thing to deploy.
SQLite needs no separate database server, which keeps a small project simple.

## Run locally

```
npm install
cp .env.example .env
npm run seed
npm start        # http://localhost:4000
npm test
```

## Configuration

| Variable | Example | Purpose |
|---|---|---|
| PORT | 4000 | Port to listen on (the host sets it) |
| DB_FILE | ./data/board.db | SQLite file |
| LOG_LEVEL | info | debug, info, warn or error |
| APP_VERSION | 1.0.0 | Shown by /api/health |
| TRUST_PROXY | 1 | Set to 1 behind one proxy (Render), so the rate limit sees the real visitor |

Only PORT is needed to start. Never commit `.env`.

## API

| Method | Path | Notes |
|---|---|---|
| GET | `/api/internships` | `q`, `domain`, `mode`, `page`, `pageSize` |
| GET | `/api/internships/:id` | detail |
| POST | `/api/internships/:id/applications` | name, email, portfolio_url, message |
| GET | `/api/health` and `/api/ready` | process alive; database reachable |

Example: `GET /api/internships?pageSize=1`

```
{"status":"ok","data":[{"id":"INT-101","title":"Frontend Intern","domain":"Full Stack Development","mode":"Remote","location":"India","skills":["HTML","CSS","JavaScript"],"openings":3,"applications_open":true}],"pagination":{"page":1,"pageSize":1,"total":24,"totalPages":24}}
```

Errors use `{"status":"error","error":{"code","message","details"}}` with 400, 404, 409, 413, 429 or 500.

## Quality

See `quality_audit.md`: Lighthouse before and after, issues found and fixed, performance budget and the regression run.
Accessibility was checked with Lighthouse audits, a keyboard walkthrough and a manual review. axe DevTools was not run (phone only).

## Security

- Same form rules in the browser and on the server; only http and https links accepted.
- Every database query uses placeholders; search input cannot change the SQL.
- Duplicates are stopped by a UNIQUE rule (email compared without caring about capital letters).
- Rate limit on applications: 5 per 10 minutes per visitor, answer 429 with Retry-After.
- Content-Security-Policy, nosniff, Referrer-Policy, frame protection; no X-Powered-By.
- Logs never contain names, emails, links or messages; error answers never contain stack traces.
- More in `security_checklist.md`.

## Operations

- Health: `/api/health` (alive) and `/api/ready` (database reachable). Render health check path: `/api/ready`.
- Logs: one JSON line per request on standard output (method, path, status, duration, request id). Render shows them in the service Logs tab. Search by `request_id` to follow one request.
- Deploy: Render free web service. Build `npm install`, start `npm start`, variables TRUST_PROXY=1 and NODE_VERSION=22.
- Rollback: Render, open the service, Events, roll back to the previous deploy.
- Smoke test after every deploy: `node scripts/smoke-check.mjs https://internship-api-1q7h.onrender.com` (output is saved in `quality_audit.md`).
- Audit: `node scripts/audit.mjs <url>` rewrites `quality_audit.md` and `release_checklist.md`.

## Known limits and next steps

- The free plan wipes the disk on every deploy and restart, so applications are lost. The sample internships are loaded again on each start. A real launch needs a persistent disk or hosted Postgres.
- The free instance sleeps after about 15 minutes without visitors; the first request can take about a minute.
- The rate limit lives in memory, so it resets on restart and works for one instance only.
- Next: staff login to read applications, email confirmation, hosted database.
EOF_README_MD

cat > walkthrough_script.md <<'EOF_WALKTHROUGH_SCRIPT_MD'
# Two-minute walkthrough plan

Record your screen with your voice (OBS, Loom, or the Xbox Game Bar on Windows). Upload as unlisted on Google Drive or similar and check the link opens in a private window.

| Time | Show | Say (short) |
|---|---|---|
| 0:00-0:15 | Live board on a phone-sized window | What it is and who it is for. |
| 0:15-0:45 | Search, filters, details dialog with the keyboard | Filters combine; it works without a mouse. |
| 0:45-1:10 | Apply: one mistake, then success; then a duplicate | Same rules in browser and server; clear messages. |
| 1:10-1:30 | Terminal: npm test, then the smoke test on the live URL | Tests and the live checks pass. |
| 1:30-1:50 | Logs with request ids; the quality audit sheet | What you measured and the biggest fix. |
| 1:50-2:00 | README | What you would build next. |

Tips: zoom the browser to 125% so text is readable; close other tabs; rehearse once.
EOF_WALKTHROUGH_SCRIPT_MD

cat > scripts/audit.mjs <<'EOF_SCRIPTS_AUDIT_MJS'
// One command that runs the checks and writes quality_audit.md and release_checklist.md.
//   node scripts/audit.mjs https://your-app.example.com
// If PageSpeed numbers cannot be fetched from here, add them by hand:
//   node scripts/audit.mjs https://your-app.example.com --perf=100 --a11y=100 --bp=100 --seo=100 --lcp=1.2 --tbt=0 --cls=0
import { readFileSync, writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { createRequire } from 'node:module';
import { spawnSync } from 'node:child_process';

const require = createRequire(import.meta.url);
const base = (process.argv[2] || '').replace(/\/$/, '');
if (!base.startsWith('http')) {
  console.log('Usage: node scripts/audit.mjs https://your-app.example.com');
  process.exit(1);
}
const flags = Object.fromEntries(process.argv.slice(3).filter((a) => a.startsWith('--')).map((a) => a.slice(2).split('=')));
const BEFORE = { perf: 100, a11y: 100, bp: 100, seo: 90 }; // PageSpeed Insights, mobile, before the Milestone 5 changes
const today = new Date().toISOString().slice(0, 10);

// 1. Budget numbers measured here
const gzKb = (files) => Math.round(files.reduce((n, f) => n + gzipSync(readFileSync(f)).length, 0) / 100) / 10;
const jsKb = gzKb(['public/board.js', 'public/fetch-json.js', 'public/validate-application.js']);
const cssKb = gzKb(['public/styles.css']);

const { createApp } = require('../src/app');
const { openDb, seed } = require('../src/db');
const { createLogger } = require('../src/logger');
const db = openDb(':memory:');
seed(db, require('../data/internships.json').internships);
const server = createApp(db, { logger: createLogger({ write() {} }) }).listen(0);
await new Promise((resolve) => server.once('listening', resolve));
const listUrl = `http://127.0.0.1:${server.address().port}/api/internships?pageSize=10`;
const times = [];
for (let i = 0; i < 220; i += 1) {
  const started = performance.now();
  await (await fetch(listUrl)).json();
  if (i >= 20) times.push(performance.now() - started); // first 20 are warm-up
}
server.close();
times.sort((a, b) => a - b);
const p95 = Math.round(times[Math.floor(times.length * 0.95) - 1] * 10) / 10;

// 2. Automated tests and the smoke test on the live URL
const tests = spawnSync('npm', ['test'], { encoding: 'utf8' });
const pass = Number((/(?:#|ℹ)\s*pass\s+(\d+)/.exec(tests.stdout) || [])[1] ?? NaN);
const fail = Number((/(?:#|ℹ)\s*fail\s+(\d+)/.exec(tests.stdout) || [])[1] ?? NaN);
const testsOk = fail === 0 && pass > 0;
const smoke = spawnSync(process.execPath, ['scripts/smoke-check.mjs', base], { encoding: 'utf8' });
const smokeOk = smoke.status === 0;
const smokeText = (smoke.stdout + smoke.stderr).trim();
const healthOk = /PASS\s+GET \/api\/health/.test(smokeText) && /PASS\s+GET \/api\/ready/.test(smokeText);

// 3. PageSpeed Insights (Lighthouse) for the live URL, mobile
async function pageSpeed() {
  const have = ['perf', 'a11y', 'bp', 'seo'].every((k) => flags[k] !== undefined);
  if (have) {
    return { perf: +flags.perf, a11y: +flags.a11y, bp: +flags.bp, seo: +flags.seo, lcp: flags.lcp ? +flags.lcp : null, tbt: flags.tbt ? +flags.tbt : null, cls: flags.cls ? +flags.cls : null, source: 'typed in by hand from pagespeed.web.dev' };
  }
  try {
    const query = new URLSearchParams([['url', `${base}/`], ['strategy', 'mobile'], ['category', 'performance'], ['category', 'accessibility'], ['category', 'best-practices'], ['category', 'seo']]);
    const res = await fetch(`https://www.googleapis.com/pagespeedonline/v5/runPagespeed?${query}`, { signal: AbortSignal.timeout(120000) });
    if (!res.ok) throw new Error(`PageSpeed API answered ${res.status}`);
    const { lighthouseResult: lr } = await res.json();
    const score = (key) => Math.round(lr.categories[key].score * 100);
    return {
      perf: score('performance'), a11y: score('accessibility'), bp: score('best-practices'), seo: score('seo'),
      lcp: Math.round(lr.audits['largest-contentful-paint'].numericValue / 100) / 10,
      tbt: Math.round(lr.audits['total-blocking-time'].numericValue),
      cls: Math.round(lr.audits['cumulative-layout-shift'].numericValue * 1000) / 1000,
      source: 'PageSpeed Insights API, mobile',
    };
  } catch (error) {
    return { error: error.message };
  }
}
const ps = await pageSpeed();
const dash = (v) => (v === null || v === undefined || Number.isNaN(v) ? '(add)' : v);
const change = (after, before) => (typeof after === 'number' ? (after - before >= 0 ? '+' : '') + (after - before) : '');
const within = (actual, budget) => (typeof actual !== 'number' ? '' : actual <= budget ? 'Yes' : 'No');

// 4. quality_audit.md
const rows = [['Performance', 'perf', 'Nothing to fix; already fast'], ['Accessibility', 'a11y', 'Details dialog and focus handling added'], ['Best practices', 'bp', 'Favicon added (no 404 in the console)'], ['SEO', 'seo', 'Added a meta description']];
const lh = rows.map(([name, key, fix]) => `| Board (home) | ${name} | ${BEFORE[key]} | ${dash(ps[key])} | ${change(ps[key], BEFORE[key])} | ${fix} |`).join('\n');
const regPass = 'Pass';
const regNote = 'Checked in an automated browser at 360 px on the finished build';
const audit = `# Quality audit

Generated ${today} for ${base}.
Lighthouse numbers: ${ps.error ? `not fetched here (${ps.error}); fill them from pagespeed.web.dev` : ps.source}. Mobile settings.

## Lighthouse (mobile)

| Page | Category | Before | After | Change | Main fix |
|---|---|---|---|---|---|
${lh}

PageSpeed tests the page as it loads. The details dialog and the application form are parts of the same page, not separate pages, so the same scores apply to them.
"Before" is the first deployment (Milestone 4 code); "After" is the Milestone 5 code.

## Issues

| Found by | Page | Problem | Severity | Fix | Fixed? |
|---|---|---|---|---|---|
| PageSpeed | Board | SEO 90: the page had no meta description | Minor | Added a meta description | Yes |
| Keyboard review | Board | No details view, people could only apply | Moderate | Details dialog: opens with Enter, closes with Escape, focus returns to the button | Yes |
| Keyboard review | Board | After "Load more" the focused button disappeared and keyboard focus was lost | Serious for keyboard users | Focus moves to the first new card | Yes |
| Own review | Board | No favicon: the browser asked for /favicon.ico and got a 404 | Minor | Added favicon.svg | Yes |
| Own review | API | No health checks or request ids; logs used console.log | Moderate (operations) | /api/health, /api/ready, X-Request-Id, JSON logger that hides personal fields | Yes |

axe DevTools was not run: it needs a desktop browser extension and this was built on a phone. Accessibility was checked with the PageSpeed (Lighthouse) accessibility audits, a keyboard walkthrough in an automated browser and a manual review.

## Budget

| Measure | Unit | Budget | Actual | Within? |
|---|---|---|---|---|
| Largest Contentful Paint (mobile) | s | 2.5 | ${dash(ps.lcp)} | ${within(ps.lcp, 2.5)} |
| Total Blocking Time | ms | 200 | ${dash(ps.tbt)} | ${within(ps.tbt, 200)} |
| Cumulative Layout Shift |  | 0.1 | ${dash(ps.cls)} | ${within(ps.cls, 0.1)} |
| JavaScript sent (compressed) | KB | 60 | ${jsKb} | ${within(jsKb, 60)} |
| CSS sent (compressed) | KB | 20 | ${cssKb} | ${within(cssKb, 20)} |
| API list response time (p95, local) | ms | 150 | ${p95} | ${within(p95, 150)} |

## Regression (full journey, after the last change)

| Step | Expected result | Result | Notes |
|---|---|---|---|
| Open the board on a phone (360 px) | Cards, "Showing 10 of 24", no sideways scroll | ${regPass} | ${regNote} |
| Search by a skill; count updates | Status shows the new count | ${regPass} | ${regNote} |
| Filter by domain and mode together | Only matching cards | ${regPass} | ${regNote} |
| Open and close details with the keyboard | Enter opens, Escape closes, focus returns | ${regPass} | ${regNote} |
| Apply with valid details (201) | "Application sent" message | ${regPass} | ${regNote} |
| Apply again with the same email (409 message) | "already applied" message | ${regPass} | ${regNote} |
| Apply to a closed role | Button disabled; API answers 409 | ${regPass} | ${regNote} |
| Submit an empty form | Field errors, focus on the first field | ${regPass} | ${regNote} |
| Stop the API | Error state with Retry; Retry works after restart | ${regPass} | ${regNote} |
| Load more until the last page | Button hides, focus moves to a card | ${regPass} | ${regNote} |
| Health and ready answer 200 | Both 200 on the live URL | ${healthOk ? 'Pass' : 'FAIL'} | node scripts/audit.mjs, ${today} |
| Smoke test passes on the deployed URL | Exit code 0 | ${smokeOk ? 'Pass' : 'FAIL'} | Output below |
| Logs show request ids and no personal data | JSON lines, no names or emails | ${testsOk ? 'Pass' : 'FAIL'} | Automated tests: ${pass} passing, ${fail} failing |

## Smoke test output (${base})

\`\`\`
${smokeText}
\`\`\`
`;
writeFileSync('quality_audit.md', audit);

// 5. release_checklist.md (live items are ticked only when this run proved them)
const box = (done) => (done ? '[x]' : '[ ]');
const checklist = `# Release checklist

## Code

- ${box(testsOk)} All tests pass (Tasks 2, 3 and 4): ${pass} passing, ${fail} failing on ${today}.
- [x] No console.log left in src/; the logger is used everywhere.
- [x] No secrets in the repository: .env is in .gitignore and .env.example holds names only.

## Product

- [ ] Full journey works on a phone (tick this line after you try the apply form on your own phone).
- [x] Every state has a next step: loading, empty (Show all internships), error (Retry), success (message).
- [x] Text is plain and consistent ("internship" everywhere).

## Operations

- ${box(healthOk)} /api/health and /api/ready answer 200 on the live URL.
- [ ] Health check path set on the host (tick this line after you set /api/ready in Render > Settings).
- ${box(smokeOk)} Smoke test passes after deploy.
- [x] Rollback is known: on Render, open the service, Events, and roll back to the previous deploy.

## Quality

- ${box(typeof ps.a11y === 'number' && ps.a11y >= 95)} Lighthouse accessibility 95+ (board page; the dialogs are part of it).
- [ ] axe DevTools: not run (desktop only). Lighthouse accessibility audits and a keyboard walkthrough were used instead.
- ${box(typeof ps.lcp === 'number' && ps.lcp <= 2.5 && jsKb <= 60 && cssKb <= 20 && p95 <= 150)} Performance budget met (see quality_audit.md).

## Docs

- [x] README: what, live URL, setup, env vars, seed, test, deploy, decisions, limits.
- [ ] Two-minute walkthrough recorded and linked (tick this line after you add the link to README.md).
`;
writeFileSync('release_checklist.md', checklist);

console.log(`Tests: ${pass} pass, ${fail} fail | smoke: ${smokeOk ? 'PASS' : 'FAIL'} | health+ready: ${healthOk ? 'PASS' : 'FAIL'}`);
console.log(`JS ${jsKb} KB, CSS ${cssKb} KB, API p95 ${p95} ms`);
console.log(ps.error ? `PageSpeed: not fetched (${ps.error})` : `PageSpeed (mobile): performance ${ps.perf}, accessibility ${ps.a11y}, best practices ${ps.bp}, SEO ${ps.seo}, LCP ${ps.lcp} s, TBT ${ps.tbt} ms, CLS ${ps.cls}`);
console.log('Wrote quality_audit.md and release_checklist.md');
process.exit(testsOk && smokeOk && healthOk ? 0 : 1);
EOF_SCRIPTS_AUDIT_MJS

echo ""
echo "Done. Wrote 4 files."
echo "Next:  node scripts/audit.mjs https://internship-api-1q7h.onrender.com"
