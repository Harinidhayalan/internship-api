# Internship board: secure integration (Task 3)

Express + SQLite API with a browser front end (search, filters, cards, application form).
The page and the API are served by the same Express app, so no CORS setup is needed.

## Setup

```
npm install
npm start        # http://localhost:4000
npm test         # all automated tests
```

Environment variables (names only, see `.env.example`): `PORT`, `DB_PATH`, `TRUST_PROXY`.
The database file is created and seeded from `data/internships.json` on first start.

## Project layout

| Path | What it does |
|---|---|
| `src/app.js` | `createApp(db, options)`: headers, JSON limit, static files, routes, error handlers |
| `src/applications.js` | `POST /api/internships/:id/applications` |
| `src/security.js` | Security headers and the rate limiter |
| `src/db.js` | Schema, `openDb`, `seed` |
| `shared/validate-application.js` | Form rules used by the server (`require`) |
| `public/validate-application.js` | The **same file**, copied for the browser (keep both identical) |
| `public/` | `index.html`, `board.js`, `fetch-json.js`, `styles.css` |
| `test/` | `security.test.js` (Task 3) and `internships.test.js` (Task 2 API) |
| `task2-api/` | The earlier Task 2 version of the API, kept for reference |

## API

Success: `{ "status": "ok", "data": ..., "pagination": { page, pageSize, total, totalPages } }`
Error: `{ "status": "error", "error": { "code", "message", "details": [{ "field", "message" }] } }`

| Method | Path | Notes |
|---|---|---|
| GET | `/api/internships` | `q`, `domain`, `mode`, `page`, `pageSize` |
| GET | `/api/internships/:id` | detail |
| POST | `/api/internships` | create |
| PUT | `/api/internships/:id` | update |
| DELETE | `/api/internships/:id` | delete |
| POST | `/api/internships/:id/applications` | apply (name, email, portfolio_url, message) |

Status codes: 200, 201, 400 `VALIDATION_ERROR`, 404 `NOT_FOUND`, 409 `APPLICATIONS_CLOSED` or
`DUPLICATE_APPLICATION`, 413, 429 `RATE_LIMITED` (with `Retry-After`), 500.

## Security notes

- **One rule set for browser and server.** The server validates again; browser checks are only for speed.
- **Only http and https links** are accepted for the portfolio link.
- **Parameterised queries.** Every value goes through a `?` placeholder (search too).
- **Duplicates** are stopped by a `UNIQUE (internship_id, email)` rule with `COLLATE NOCASE`.
- **Rate limit:** 5 applications per 10 minutes per IP, then 429 with `Retry-After`.
- **Headers:** Content-Security-Policy (`default-src 'self'`, `frame-ancestors 'none'`), `nosniff`,
  `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy`; no `X-Powered-By`.
- **Body limit:** 20 kb.
- **Output:** cards and messages use `textContent`, never `innerHTML`.
- **Logs** hold method, path, status and ids only. No names, emails, links or messages. No stack traces in answers.
- **Behind a proxy** (Render, Railway, Fly, Codespaces): set `TRUST_PROXY=1`, otherwise every visitor looks like
  the proxy and shares one rate limit.

## Data note

`data/internships.json` has 24 records. INT-101 to INT-105 are the supplied records; INT-106 to INT-124 were added
so the tests have a full list (INT-108 has `applications_open: 0` to test closed roles).

See `security_checklist.md` and `test_report.md` for the checklist and test results.
