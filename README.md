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
