# Internship API

REST API for internship records, built with Node.js, Express and SQLite.

## Setup

```
npm install
npm start
```

The server runs on port 3000. The database is created and seeded from `seed.json` on first start. See `.env.example` for environment variables (no secrets).

## Tests

```
bash test.sh
```

Latest result: 20 passed, 0 failed.

## Response format

Success: `{ "status": "success", "data": ..., "pagination": {...} }`

Error: `{ "status": "error", "message": "...", "details": [...] }`

## Endpoints

| Method | Path | Notes |
|---|---|---|
| GET | /api/internships | page, limit, domain, mode, search |
| GET | /api/internships/:id | detail |
| POST | /api/internships | create |
| PUT | /api/internships/:id | update |
| DELETE | /api/internships/:id | delete |
| POST | /api/applications | apply to an internship |

## Status codes

200 OK, 201 Created, 400 validation error, 404 not found, 409 duplicate, 500 server error.

## Validation

- Missing name, invalid email and unsafe URLs (only http/https allowed) are rejected.
- Duplicate applications (same email and internship) are rejected.
- Logs contain only method, path and status, never applicant data.
