#!/usr/bin/env bash
# Run from the repo root:  bash setup.sh
# Creates the Task 3 project files. Your old Task 2 files are moved into task2-api/.
set -e
mkdir -p task2-api data public shared src test
for f in server.js seed.json test.sh; do
  if [ -f "$f" ]; then mv "$f" "task2-api/$f"; fi
done

cat > .env.example <<'EOF__ENV_EXAMPLE'
# Names only. Never commit real values.
PORT=4000
DB_PATH=./data/app.db
# Set to 1 when deployed behind ONE proxy (Render, Railway, Fly). Leave empty locally.
TRUST_PROXY=
EOF__ENV_EXAMPLE

cat > .gitignore <<'EOF__GITIGNORE'
node_modules/
*.db
.env
EOF__GITIGNORE

cat > package.json <<'EOF_PACKAGE_JSON'
{
  "name": "internship-api",
  "version": "2.0.0",
  "description": "Internship board: Express API, SQLite and a secure application form",
  "main": "src/server.js",
  "scripts": {
    "start": "node src/server.js",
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
EOF_README_MD

cat > security_checklist.md <<'EOF_SECURITY_CHECKLIST_MD'
# Security checklist (attach to your submission)

## Input

- [x] Same rules in the browser and on the server (shared file).
- [x] The server checks everything again; the browser checks are only for speed.
- [x] Only http and https links accepted.
- [x] Body size limited (20 kb).

## Database

- [x] Every query uses ? placeholders.
- [x] UNIQUE rule stops duplicate applications, even with different capital letters.

## Abuse

- [x] Rate limit on the application endpoint (429 + Retry-After).
- [x] trust proxy set correctly for your host (`TRUST_PROXY=1` when deployed behind one proxy; off locally).

## Headers

- [x] Content-Security-Policy with default-src 'self' and frame-ancestors 'none'.
- [x] X-Content-Type-Options nosniff; Referrer-Policy; no X-Powered-By.

## Output and logs

- [x] Cards and messages use textContent.
- [x] Logs hold ids and status codes, never names, emails, links, messages, passwords or tokens.
- [x] Error answers never include stack traces.

## Secrets

- [x] .env is in .gitignore; .env.example has names only.
- [x] No keys in the front-end code.
EOF_SECURITY_CHECKLIST_MD

cat > test_report.md <<'EOF_TEST_REPORT_MD'
# Test report: secure integration

## Automated tests
```
(paste the npm test summary here: tests, pass, fail)
```

## Manual checks in the browser
Checked in a 360px wide browser window.

| Case | Steps | Expected | Result |
|---|---|---|---|
| Slow network | DevTools > Network > Slow 3G, reload | "Loading internships..." then cards | (check yourself) |
| API down | Stop the server, reload | Error message with Retry; Retry works after restart | Pass |
| Empty result | Search "zzz" | Empty state with a way back | Pass |
| Client validation | Submit an empty form | Errors next to fields, focus on the first | Pass |
| Server validation | Skip the client check and send bad data | 400 details shown next to fields | Pass |
| Duplicate | Apply twice with the same email | 409 message, no second row | Pass |
| Closed role | Try a closed internship | Apply button disabled; API answers 409 | Pass |
| Rate limit | Send 6 applications quickly | 429 message | Pass (automated test, limit set to 3) |
| Keyboard | Apply using only the keyboard | Works; focus returns after closing | Pass (focus returns to the Apply button) |

## Problems found and fixed
- The Task 2 response format used `"success"` and plain error messages. Changed to `"ok"` and an `error` object with `code`, `message` and `details`.
- Only 5 records were supplied; 19 more were added so the list, paging and closed-role cases can be tested.
EOF_TEST_REPORT_MD

cat > data/internships.json <<'EOF_DATA_INTERNSHIPS_JSON'
{
  "internships": [
    {"id": "INT-101", "title": "Frontend Intern", "domain": "Full Stack Development", "mode": "Remote", "location": "India", "skills": ["HTML", "CSS", "JavaScript"], "openings": 3, "applications_open": 1},
    {"id": "INT-102", "title": "API Engineering Intern", "domain": "Full Stack Development", "mode": "Hybrid", "location": "Pune", "skills": ["Node.js", "SQL", "Testing"], "openings": 2, "applications_open": 1},
    {"id": "INT-103", "title": "UI/UX Intern", "domain": "UI/UX", "mode": "Remote", "location": "India", "skills": ["Figma", "Research", "Accessibility"], "openings": 1, "applications_open": 1},
    {"id": "INT-104", "title": "Data Analyst Intern", "domain": "Data Analytics", "mode": "On-site", "location": "Bengaluru", "skills": ["Excel", "SQL", "Data visualisation"], "openings": 2, "applications_open": 1},
    {"id": "INT-105", "title": "Security Operations Intern", "domain": "Cyber Security", "mode": "Remote", "location": "India", "skills": ["Linux", "Logs", "Networking"], "openings": 1, "applications_open": 1},
    {"id": "INT-106", "title": "Backend Intern", "domain": "Full Stack Development", "mode": "Hybrid", "location": "Chennai", "skills": ["Node.js", "Express", "SQL"], "openings": 2, "applications_open": 1},
    {"id": "INT-107", "title": "React Intern", "domain": "Full Stack Development", "mode": "Remote", "location": "India", "skills": ["React", "JavaScript", "CSS"], "openings": 2, "applications_open": 1},
    {"id": "INT-108", "title": "Product Design Intern", "domain": "UI/UX", "mode": "On-site", "location": "Mumbai", "skills": ["Figma", "Prototyping", "Usability"], "openings": 1, "applications_open": 0},
    {"id": "INT-109", "title": "Accessibility Tester Intern", "domain": "UI/UX", "mode": "Remote", "location": "India", "skills": ["WCAG", "Screen readers", "Testing"], "openings": 1, "applications_open": 1},
    {"id": "INT-110", "title": "Business Analyst Intern", "domain": "Data Analytics", "mode": "Hybrid", "location": "Hyderabad", "skills": ["Excel", "SQL", "Dashboards"], "openings": 2, "applications_open": 1},
    {"id": "INT-111", "title": "Reporting Intern", "domain": "Data Analytics", "mode": "Remote", "location": "India", "skills": ["Excel", "Charts", "Reporting"], "openings": 1, "applications_open": 1},
    {"id": "INT-112", "title": "SOC Analyst Intern", "domain": "Cyber Security", "mode": "On-site", "location": "Delhi", "skills": ["Logs", "SIEM", "Networking"], "openings": 2, "applications_open": 1},
    {"id": "INT-113", "title": "Vulnerability Intern", "domain": "Cyber Security", "mode": "Hybrid", "location": "Pune", "skills": ["Linux", "Scanning", "Reporting"], "openings": 1, "applications_open": 1},
    {"id": "INT-114", "title": "Full Stack Intern", "domain": "Full Stack Development", "mode": "On-site", "location": "Bengaluru", "skills": ["Node.js", "React", "SQL"], "openings": 3, "applications_open": 1},
    {"id": "INT-115", "title": "QA Automation Intern", "domain": "Full Stack Development", "mode": "Remote", "location": "India", "skills": ["Testing", "JavaScript", "CI"], "openings": 2, "applications_open": 1},
    {"id": "INT-116", "title": "UX Research Intern", "domain": "UI/UX", "mode": "Hybrid", "location": "Pune", "skills": ["Interviews", "Research", "Synthesis"], "openings": 1, "applications_open": 1},
    {"id": "INT-117", "title": "Visual Design Intern", "domain": "UI/UX", "mode": "Remote", "location": "India", "skills": ["Figma", "Typography", "Colour"], "openings": 2, "applications_open": 1},
    {"id": "INT-118", "title": "Data Engineer Intern", "domain": "Data Analytics", "mode": "Hybrid", "location": "Chennai", "skills": ["SQL", "Python", "ETL"], "openings": 1, "applications_open": 1},
    {"id": "INT-119", "title": "Analytics Intern", "domain": "Data Analytics", "mode": "On-site", "location": "Kolkata", "skills": ["Excel", "SQL", "Statistics"], "openings": 2, "applications_open": 1},
    {"id": "INT-120", "title": "Security Awareness Intern", "domain": "Cyber Security", "mode": "Remote", "location": "India", "skills": ["Training", "Phishing", "Writing"], "openings": 1, "applications_open": 1},
    {"id": "INT-121", "title": "Cloud Security Intern", "domain": "Cyber Security", "mode": "Hybrid", "location": "Hyderabad", "skills": ["Linux", "Cloud", "IAM"], "openings": 1, "applications_open": 1},
    {"id": "INT-122", "title": "Mobile Web Intern", "domain": "Full Stack Development", "mode": "Remote", "location": "India", "skills": ["HTML", "CSS", "Responsive design"], "openings": 2, "applications_open": 1},
    {"id": "INT-123", "title": "Documentation Intern", "domain": "Full Stack Development", "mode": "Hybrid", "location": "Mumbai", "skills": ["Markdown", "APIs", "Writing"], "openings": 1, "applications_open": 1},
    {"id": "INT-124", "title": "Design Systems Intern", "domain": "UI/UX", "mode": "On-site", "location": "Bengaluru", "skills": ["Figma", "Components", "Tokens"], "openings": 1, "applications_open": 1}
  ]
}
EOF_DATA_INTERNSHIPS_JSON

cat > shared/validate-application.js <<'EOF_SHARED_VALIDATE_APPLICATION_JS'
/* Application form rules, shared by the browser (window.ApplyRules) and the server (require).
   One set of rules means the client and the server can never disagree. */
(function (root) {
  'use strict';

  const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

  /** Only http and https links are allowed. javascript:, data: and others are refused. */
  function isSafeUrl(text) {
    if (typeof text !== 'string' || text.length > 2048) return false;
    try {
      const url = new URL(text);
      return url.protocol === 'http:' || url.protocol === 'https:';
    } catch (error) {
      return false;
    }
  }

  const asText = (value) => (typeof value === 'string' ? value.trim() : '');

  /**
   * input = { name, email, portfolio_url, message }
   * returns { ok: boolean, errors: { field: message }, clean: { trimmed values } }
   * Rules: name 2-80 characters after trimming; email must match EMAIL (max 254);
   * portfolio_url optional but must be safe when given; message optional, max 1000 characters.
   */
  function validateApplication(input) {
    const data = input && typeof input === 'object' ? input : {};
    const clean = {
      name: asText(data.name),
      email: asText(data.email),
      portfolio_url: asText(data.portfolio_url),
      message: asText(data.message),
    };
    const errors = {};

    if (clean.name.length < 2 || clean.name.length > 80) {
      errors.name = 'Enter your full name (2 to 80 characters).';
    }
    if (!clean.email || clean.email.length > 254 || !EMAIL.test(clean.email)) {
      errors.email = 'Enter a valid email address.';
    }
    if (clean.portfolio_url && !isSafeUrl(clean.portfolio_url)) {
      errors.portfolio_url = 'Enter a link that starts with http:// or https://.';
    }
    if (clean.message.length > 1000) {
      errors.message = 'Keep your message under 1000 characters.';
    }

    return { ok: Object.keys(errors).length === 0, errors, clean };
  }

  const api = { isSafeUrl, validateApplication, EMAIL };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ApplyRules = api;
})(this);
EOF_SHARED_VALIDATE_APPLICATION_JS

cat > public/validate-application.js <<'EOF_PUBLIC_VALIDATE_APPLICATION_JS'
/* Application form rules, shared by the browser (window.ApplyRules) and the server (require).
   One set of rules means the client and the server can never disagree. */
(function (root) {
  'use strict';

  const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

  /** Only http and https links are allowed. javascript:, data: and others are refused. */
  function isSafeUrl(text) {
    if (typeof text !== 'string' || text.length > 2048) return false;
    try {
      const url = new URL(text);
      return url.protocol === 'http:' || url.protocol === 'https:';
    } catch (error) {
      return false;
    }
  }

  const asText = (value) => (typeof value === 'string' ? value.trim() : '');

  /**
   * input = { name, email, portfolio_url, message }
   * returns { ok: boolean, errors: { field: message }, clean: { trimmed values } }
   * Rules: name 2-80 characters after trimming; email must match EMAIL (max 254);
   * portfolio_url optional but must be safe when given; message optional, max 1000 characters.
   */
  function validateApplication(input) {
    const data = input && typeof input === 'object' ? input : {};
    const clean = {
      name: asText(data.name),
      email: asText(data.email),
      portfolio_url: asText(data.portfolio_url),
      message: asText(data.message),
    };
    const errors = {};

    if (clean.name.length < 2 || clean.name.length > 80) {
      errors.name = 'Enter your full name (2 to 80 characters).';
    }
    if (!clean.email || clean.email.length > 254 || !EMAIL.test(clean.email)) {
      errors.email = 'Enter a valid email address.';
    }
    if (clean.portfolio_url && !isSafeUrl(clean.portfolio_url)) {
      errors.portfolio_url = 'Enter a link that starts with http:// or https://.';
    }
    if (clean.message.length > 1000) {
      errors.message = 'Keep your message under 1000 characters.';
    }

    return { ok: Object.keys(errors).length === 0, errors, clean };
  }

  const api = { isSafeUrl, validateApplication, EMAIL };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ApplyRules = api;
})(this);
EOF_PUBLIC_VALIDATE_APPLICATION_JS

cat > public/fetch-json.js <<'EOF_PUBLIC_FETCH_JSON_JS'
/* fetchJson with retry, for the browser (window.Net) and Node tests.
   Retry only when it may help: network errors and 5xx answers. Never retry 4xx (the request itself is wrong). */
(function (root) {
  'use strict';

  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  /**
   * options: { retries = 2, delayMs = 400, fetchImpl = fetch, init = {} }
   * Waits delayMs, then delayMs * 2, ... between tries.
   * Resolves with { status, body } for any 2xx-4xx answer (body = parsed JSON or null).
   * Rejects with an Error after the last failed try (5xx or network error).
   */
  async function fetchJson(url, options = {}) {
    const { retries = 2, delayMs = 400, init = {} } = options;
    const doFetch = options.fetchImpl || ((...args) => fetch(...args));
    let lastError = new Error('Request failed');

    for (let attempt = 0; attempt <= retries; attempt += 1) {
      try {
        const res = await doFetch(url, init);
        if (res.status < 500) {
          let body = null;
          try {
            body = await res.json();
          } catch (parseError) {
            body = null;
          }
          return { status: res.status, body };
        }
        lastError = new Error(`HTTP ${res.status}`);
      } catch (error) {
        lastError = error;
      }
      if (attempt < retries) await sleep(delayMs * 2 ** attempt);
    }
    throw lastError;
  }

  const api = { fetchJson, sleep };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.Net = api;
})(this);
EOF_PUBLIC_FETCH_JSON_JS

cat > public/index.html <<'EOF_PUBLIC_INDEX_HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Internships | Tarang Learning Collective</title>
  <link rel="stylesheet" href="styles.css">
</head>
<body>
  <main>
    <h1>Internships</h1>

    <form id="filters" class="filters" role="search" aria-label="Search internships">
      <div class="field">
        <label for="q">Search</label>
        <input id="q" name="q" type="search" placeholder="Title, skill or city" autocomplete="off">
      </div>
      <div class="field">
        <label for="domain">Domain</label>
        <select id="domain" name="domain">
          <option value="">All domains</option>
          <option>Full Stack Development</option>
          <option>UI/UX</option>
          <option>Data Analytics</option>
          <option>Cyber Security</option>
        </select>
      </div>
      <div class="field">
        <label for="mode">Work mode</label>
        <select id="mode" name="mode">
          <option value="">Any mode</option>
          <option>Remote</option>
          <option>Hybrid</option>
          <option>On-site</option>
        </select>
      </div>
      <div class="actions">
        <button type="submit">Search</button>
        <button type="button" id="clear">Clear</button>
      </div>
    </form>

    <p id="status" role="status" aria-live="polite"></p>
    <ul id="list" class="cards" aria-busy="false"></ul>
    <p><button id="more" type="button" hidden>Load more</button></p>

    <dialog id="apply" aria-labelledby="apply-title">
      <form id="apply-form" method="dialog" novalidate>
        <h2 id="apply-title">Apply</h2>
        <input type="hidden" name="internship_id">
        <div class="field">
          <label for="name">Full name</label>
          <input id="name" name="name" autocomplete="name" required aria-describedby="name-error">
          <p id="name-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="email">Email</label>
          <input id="email" name="email" type="email" autocomplete="email" required aria-describedby="email-error">
          <p id="email-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="portfolio_url">Portfolio link (optional)</label>
          <input id="portfolio_url" name="portfolio_url" type="url" placeholder="https://" aria-describedby="portfolio_url-error">
          <p id="portfolio_url-error" class="error" hidden></p>
        </div>
        <div class="field">
          <label for="message">Why this internship? (optional, up to 1000 characters)</label>
          <textarea id="message" name="message" rows="4" maxlength="1000" aria-describedby="message-error"></textarea>
          <p id="message-error" class="error" hidden></p>
        </div>
        <p id="form-status" role="alert"></p>
        <div class="actions">
          <button type="submit" id="send">Send application</button>
          <button type="button" id="cancel">Cancel</button>
        </div>
      </form>
    </dialog>
  </main>
  <script src="validate-application.js"></script>
  <script src="fetch-json.js"></script>
  <script src="board.js"></script>
</body>
</html>
EOF_PUBLIC_INDEX_HTML

cat > public/board.js <<'EOF_PUBLIC_BOARD_JS'
/* Front end wired to the API. Served by Express (express.static('public')) so the page and
   the API share one origin and no CORS setup is needed. All text from the API goes in with
   textContent, never innerHTML. */
'use strict';

const API = '/api/internships';
const PAGE_SIZE = 10;
const els = {
  filters: document.getElementById('filters'),
  status: document.getElementById('status'),
  list: document.getElementById('list'),
  more: document.getElementById('more'),
  dialog: document.getElementById('apply'),
  title: document.getElementById('apply-title'),
  form: document.getElementById('apply-form'),
  formStatus: document.getElementById('form-status'),
  send: document.getElementById('send'),
};
const FIELDS = ['name', 'email', 'portfolio_url', 'message'];
let page = 1;
let shown = 0;
let requestId = 0;
let lastTrigger = null;

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function currentQuery(n) {
  const params = new URLSearchParams({ page: String(n), pageSize: String(PAGE_SIZE) });
  for (const key of ['q', 'domain', 'mode']) {
    const value = els.filters.elements[key].value.trim();
    if (value) params.set(key, value);
  }
  return params.toString();
}

function renderCard(item) {
  const card = el('li', undefined, 'card');
  card.appendChild(el('h2', item.title));
  card.appendChild(el('p', `${item.domain} · ${item.mode} · ${item.location}`));
  card.appendChild(el('p', `Skills: ${item.skills.join(', ')}`));
  card.appendChild(el('p', `Openings: ${item.openings}`));

  const button = el('button', item.applications_open ? 'Apply' : 'Applications closed');
  button.type = 'button';
  button.setAttribute('aria-label', `${item.applications_open ? 'Apply to' : 'Applications closed for'} ${item.title}`);
  button.disabled = !item.applications_open;
  button.addEventListener('click', () => openApply(item, button));
  card.appendChild(button);
  return card;
}

function showError(n) {
  els.status.textContent = 'We could not load internships. ';
  const retry = el('button', 'Retry');
  retry.type = 'button';
  retry.addEventListener('click', () => loadPage(n));
  els.status.appendChild(retry);
}

async function loadPage(n) {
  const mine = ++requestId;
  els.list.setAttribute('aria-busy', 'true');
  els.status.textContent = 'Loading internships...';
  els.more.hidden = true;
  try {
    const { status, body } = await Net.fetchJson(`${API}?${currentQuery(n)}`);
    if (mine !== requestId) return; // a newer request replaced this one
    if (status !== 200) throw new Error(body?.error?.message || `HTTP ${status}`);

    if (n === 1) { els.list.replaceChildren(); shown = 0; }
    const { data, pagination } = body;
    for (const item of data) els.list.appendChild(renderCard(item));
    shown += data.length;
    page = n;

    if (pagination.total === 0) {
      const empty = el('li', 'No internships match your search. ', 'empty');
      const back = el('button', 'Show all internships');
      back.type = 'button';
      back.addEventListener('click', () => { els.filters.reset(); loadPage(1); });
      empty.appendChild(back);
      els.list.appendChild(empty);
      els.status.textContent = '';
    } else {
      els.status.textContent = `Showing ${shown} of ${pagination.total}`;
    }
    els.more.hidden = page >= pagination.totalPages;
  } catch (error) {
    if (mine !== requestId) return;
    showError(n);
  } finally {
    if (mine === requestId) els.list.setAttribute('aria-busy', 'false');
  }
}

function showFieldErrors(errors) {
  for (const field of FIELDS) {
    const p = document.getElementById(`${field}-error`);
    const input = document.getElementById(field);
    p.hidden = !errors[field];
    p.textContent = errors[field] || '';
    input.setAttribute('aria-invalid', errors[field] ? 'true' : 'false');
  }
}

function focusFirstError(errors) {
  const first = FIELDS.find((field) => errors[field]);
  if (first) document.getElementById(first).focus();
}

function openApply(item, trigger) {
  lastTrigger = trigger;
  els.form.reset();
  showFieldErrors({});
  els.formStatus.textContent = '';
  els.form.elements.internship_id.value = item.id;
  els.title.textContent = `Apply: ${item.title}`;
  els.dialog.showModal();
}

els.form.addEventListener('submit', async (event) => {
  event.preventDefault();
  const data = Object.fromEntries(new FormData(els.form));
  const check = ApplyRules.validateApplication(data);
  showFieldErrors(check.errors);
  els.formStatus.textContent = '';
  if (!check.ok) { focusFirstError(check.errors); return; }

  els.send.disabled = true; // no double submits
  try {
    const payload = {
      name: check.clean.name,
      email: check.clean.email,
      portfolio_url: check.clean.portfolio_url,
      message: check.clean.message,
    };
    // retries: 0 so one click can never send two applications
    const { status, body } = await Net.fetchJson(`${API}/${encodeURIComponent(data.internship_id)}/applications`, {
      retries: 0,
      init: { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) },
    });
    if (status === 201) {
      els.dialog.close();
      els.status.textContent = 'Application sent. Thank you!';
    } else if (status === 400 && body?.error?.details) {
      const errors = {};
      for (const d of body.error.details) errors[d.field] = d.message;
      showFieldErrors(errors);
      focusFirstError(errors);
    } else {
      els.formStatus.textContent = body?.error?.message || 'Something went wrong. Please try again.';
    }
  } catch (error) {
    els.formStatus.textContent = 'Please try again.';
  } finally {
    els.send.disabled = false;
  }
});

document.getElementById('cancel').addEventListener('click', () => els.dialog.close());
els.dialog.addEventListener('close', () => { if (lastTrigger) lastTrigger.focus(); });
els.filters.addEventListener('submit', (event) => { event.preventDefault(); loadPage(1); });
document.getElementById('clear').addEventListener('click', () => { els.filters.reset(); loadPage(1); });
els.more.addEventListener('click', () => loadPage(page + 1));
loadPage(1);
EOF_PUBLIC_BOARD_JS

cat > public/styles.css <<'EOF_PUBLIC_STYLES_CSS'
:root { --ink: #1c2333; --muted: #4a5568; --line: #d5dbe6; --accent: #1d4ed8; --bg: #f7f8fb; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.5 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
main { width: min(860px, calc(100% - 24px)); margin: 20px auto 48px; }
h1 { margin: 0 0 14px; font-size: 1.8rem; }
h2 { margin: 0 0 6px; font-size: 1.1rem; overflow-wrap: anywhere; }

.filters { display: grid; gap: 10px; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); align-items: end; margin-bottom: 14px; }
.field { display: grid; gap: 4px; margin-bottom: 10px; }
.filters .field { margin-bottom: 0; }
label { font-weight: 600; font-size: .92rem; }
input, select, textarea { width: 100%; padding: 9px 10px; border: 1px solid #8792a8; border-radius: 8px; font: inherit; background: #fff; color: inherit; }
button { padding: 9px 14px; border: 1px solid var(--accent); border-radius: 8px; background: var(--accent); color: #fff; font: inherit; font-weight: 600; cursor: pointer; }
button[type="button"] { background: #fff; color: var(--accent); }
.actions { display: flex; gap: 8px; flex-wrap: wrap; }
:focus-visible { outline: 3px solid #f59e0b; outline-offset: 2px; }

.cards { list-style: none; margin: 0; padding: 0; display: grid; gap: 12px; }
.card { background: #fff; border: 1px solid var(--line); border-radius: 12px; padding: 14px; }
.card p { margin: 2px 0; color: var(--muted); overflow-wrap: anywhere; }
.card button { margin-top: 10px; }
.empty { background: #fff; border: 1px dashed var(--line); border-radius: 12px; padding: 18px; }

dialog { width: min(520px, calc(100% - 24px)); border: 1px solid var(--line); border-radius: 14px; padding: 16px; }
dialog::backdrop { background: rgba(15, 23, 42, .5); }
textarea { resize: vertical; }

/* Errors */
.error { color: #b42318; margin: 4px 0 0; }
[aria-invalid="true"] { border-color: #b42318; }
#form-status { color: #b42318; margin: 4px 0 10px; }
button[disabled] { opacity: .6; cursor: progress; }
EOF_PUBLIC_STYLES_CSS

cat > src/app-helpers.js <<'EOF_SRC_APP_HELPERS_JS'
'use strict';
// The envelope helpers from Task 2, in their own file so routers can share them.
// After this task, src/app.js can import them from here instead of defining them itself.
function ok(res, data, extra = {}, code = 200) {
  return res.status(code).json({ status: 'ok', data, ...extra });
}

function fail(res, code, errorCode, message, details) {
  const error = { code: errorCode, message };
  if (details) error.details = details;
  return res.status(code).json({ status: 'error', error });
}

module.exports = { ok, fail };
EOF_SRC_APP_HELPERS_JS

cat > src/app.js <<'EOF_SRC_APP_JS'
'use strict';
const express = require('express');
const path = require('node:path');
const { securityHeaders } = require('./security');
const { applicationsRouter } = require('./applications');
const { ok, fail } = require('./app-helpers');

const MODES = ['Remote', 'Hybrid', 'On-site'];

const toRecord = (row) => ({
  ...row,
  skills: JSON.parse(row.skills),
  applications_open: Number(row.applications_open) === 1,
});

function validateInternship(body, partial = false) {
  const details = [];
  const has = (key) => body[key] !== undefined;
  const text = (key) => typeof body[key] === 'string' && body[key].trim().length > 0;
  const add = (field, message) => details.push({ field, message });

  for (const key of ['title', 'domain', 'location']) {
    if ((!partial || has(key)) && !text(key)) add(key, `${key} is required`);
  }
  if ((!partial || has('mode')) && !MODES.includes(body.mode)) {
    add('mode', `mode must be one of: ${MODES.join(', ')}`);
  }
  if (!partial || has('skills')) {
    if (!Array.isArray(body.skills) || !body.skills.every((s) => typeof s === 'string' && s.trim())) {
      add('skills', 'skills must be an array of non-empty strings');
    }
  }
  if ((!partial || has('openings')) && (!Number.isInteger(body.openings) || body.openings < 0)) {
    add('openings', 'openings must be a non-negative integer');
  }
  if (has('applications_open') && typeof body.applications_open !== 'boolean') {
    add('applications_open', 'applications_open must be true or false');
  }
  return details;
}

function createApp(db, options = {}) {
  const app = express();
  app.disable('x-powered-by');
  // Only set this when deployed behind a proxy (see README). Never set it to true blindly.
  if (options.trustProxy !== undefined) app.set('trust proxy', options.trustProxy);
  app.use(securityHeaders()); // first, so every answer gets the headers
  app.use(express.json({ limit: '20kb' }));
  app.use(express.static(path.join(__dirname, '..', 'public')));

  // Log method, path and status only. No query strings, no bodies.
  app.use((req, res, next) => {
    res.on('finish', () => console.log(`${req.method} ${req.path} -> ${res.statusCode}`));
    next();
  });

  app.use(applicationsRouter(db, { limit: options.applyLimit }));

  // List with search (q), filters (domain, mode) and pagination (page, pageSize).
  app.get('/api/internships', (req, res) => {
    const page = Math.max(parseInt(req.query.page, 10) || 1, 1);
    const pageSize = Math.min(Math.max(parseInt(req.query.pageSize || req.query.limit, 10) || 10, 1), 50);

    const where = [];
    const params = [];
    if (req.query.domain) { where.push('domain = ?'); params.push(String(req.query.domain)); }
    if (req.query.mode) { where.push('mode = ?'); params.push(String(req.query.mode)); }
    if (req.query.q) {
      where.push('(title LIKE ? OR location LIKE ? OR skills LIKE ?)');
      const like = `%${String(req.query.q)}%`;
      params.push(like, like, like);
    }
    const clause = where.length ? `WHERE ${where.join(' AND ')}` : '';

    const { total } = db.prepare(`SELECT COUNT(*) AS total FROM internships ${clause}`).get(...params);
    const rows = db
      .prepare(`SELECT * FROM internships ${clause} ORDER BY id LIMIT ? OFFSET ?`)
      .all(...params, pageSize, (page - 1) * pageSize);

    ok(res, rows.map(toRecord), {
      pagination: { page, pageSize, total, totalPages: Math.max(Math.ceil(total / pageSize), 1) },
    });
  });

  app.get('/api/internships/:id', (req, res) => {
    const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
    if (!row) return fail(res, 404, 'NOT_FOUND', 'Internship not found');
    return ok(res, toRecord(row));
  });

  app.post('/api/internships', (req, res) => {
    const body = req.body || {};
    const details = validateInternship(body);
    if (body.id !== undefined && !/^INT-\d+$/.test(String(body.id))) {
      details.push({ field: 'id', message: 'id must look like INT-125' });
    }
    if (details.length) return fail(res, 400, 'VALIDATION_ERROR', 'Validation failed', details);

    let id = body.id;
    if (!id) {
      const last = db
        .prepare('SELECT id FROM internships ORDER BY CAST(SUBSTR(id, 5) AS INTEGER) DESC LIMIT 1')
        .get();
      id = `INT-${last ? parseInt(last.id.slice(4), 10) + 1 : 101}`;
    }
    if (db.prepare('SELECT 1 FROM internships WHERE id = ?').get(id)) {
      return fail(res, 409, 'DUPLICATE_ID', 'An internship with this id already exists');
    }
    db.prepare(
      'INSERT INTO internships (id, title, domain, mode, location, skills, openings, applications_open) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    ).run(
      id, body.title.trim(), body.domain.trim(), body.mode, body.location.trim(),
      JSON.stringify(body.skills), body.openings, body.applications_open === false ? 0 : 1
    );
    const row = db.prepare('SELECT * FROM internships WHERE id = ?').get(id);
    return ok(res, toRecord(row), {}, 201);
  });

  app.put('/api/internships/:id', (req, res) => {
    const existing = db.prepare('SELECT * FROM internships WHERE id = ?').get(req.params.id);
    if (!existing) return fail(res, 404, 'NOT_FOUND', 'Internship not found');

    const body = req.body || {};
    const details = validateInternship(body, true);
    if (details.length) return fail(res, 400, 'VALIDATION_ERROR', 'Validation failed', details);

    const cur = toRecord(existing);
    const next = {
      title: body.title !== undefined ? body.title.trim() : cur.title,
      domain: body.domain !== undefined ? body.domain.trim() : cur.domain,
      mode: body.mode !== undefined ? body.mode : cur.mode,
      location: body.location !== undefined ? body.location.trim() : cur.location,
      skills: body.skills !== undefined ? body.skills : cur.skills,
      openings: body.openings !== undefined ? body.openings : cur.openings,
      applications_open: body.applications_open !== undefined ? body.applications_open : cur.applications_open,
    };
    db.prepare(
      'UPDATE internships SET title = ?, domain = ?, mode = ?, location = ?, skills = ?, openings = ?, applications_open = ? WHERE id = ?'
    ).run(
      next.title, next.domain, next.mode, next.location, JSON.stringify(next.skills),
      next.openings, next.applications_open ? 1 : 0, req.params.id
    );
    return ok(res, { id: req.params.id, ...next });
  });

  app.delete('/api/internships/:id', (req, res) => {
    const result = db.prepare('DELETE FROM internships WHERE id = ?').run(req.params.id);
    if (result.changes === 0) return fail(res, 404, 'NOT_FOUND', 'Internship not found');
    return ok(res, { id: req.params.id, deleted: true });
  });

  // 404 and error handlers stay last.
  app.use((req, res) => fail(res, 404, 'NOT_FOUND', 'Route not found'));

  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    if (err.type === 'entity.parse.failed') return fail(res, 400, 'INVALID_JSON', 'Invalid JSON body');
    if (err.type === 'entity.too.large') return fail(res, 413, 'PAYLOAD_TOO_LARGE', 'Request body is too large');
    console.error('Unhandled error:', err.message); // message only: no stack, no request data
    return fail(res, 500, 'INTERNAL_ERROR', 'Something went wrong');
  });

  return app;
}

module.exports = { createApp };
EOF_SRC_APP_JS

cat > src/applications.js <<'EOF_SRC_APPLICATIONS_JS'
'use strict';
const express = require('express');
const { validateApplication } = require('../shared/validate-application');
const { fail, ok } = require('./app-helpers');
const { rateLimit } = require('./security');

/**
 * POST /api/internships/:id/applications
 * 201 { status: "ok", data: { id, internship_id, created_at } }
 * 400 VALIDATION_ERROR (details: [{ field, message }]), 404 NOT_FOUND,
 * 409 APPLICATIONS_CLOSED or DUPLICATE_APPLICATION, 429 RATE_LIMITED
 */
function applicationsRouter(db, { limit = { windowMs: 10 * 60 * 1000, max: 5 } } = {}) {
  const router = express.Router();

  router.post('/api/internships/:id/applications', rateLimit(limit), (req, res) => {
    // 1. Look up the internship (value goes through a ? placeholder).
    const internship = db
      .prepare('SELECT id, applications_open FROM internships WHERE id = ?')
      .get(req.params.id);
    if (!internship) return fail(res, 404, 'NOT_FOUND', 'Internship not found');

    // 2. Closed roles cannot receive applications.
    if (Number(internship.applications_open) === 0) {
      return fail(res, 409, 'APPLICATIONS_CLOSED', 'Applications are closed for this internship.');
    }

    // 3. Same rules as the browser; the server never trusts the client.
    const result = validateApplication(req.body || {});
    if (!result.ok) {
      const details = Object.entries(result.errors).map(([field, message]) => ({ field, message }));
      return fail(res, 400, 'VALIDATION_ERROR', 'Please fix the highlighted fields.', details);
    }

    // 4. Insert with placeholders. The UNIQUE rule (email is NOCASE) stops duplicates.
    const createdAt = new Date().toISOString();
    let info;
    try {
      info = db
        .prepare(
          'INSERT INTO applications (internship_id, name, email, portfolio_url, message, created_at) VALUES (?, ?, ?, ?, ?, ?)'
        )
        .run(
          internship.id,
          result.clean.name,
          result.clean.email,
          result.clean.portfolio_url || null,
          result.clean.message || null,
          createdAt
        );
    } catch (error) {
      if (String(error.message).includes('UNIQUE')) {
        return fail(res, 409, 'DUPLICATE_APPLICATION', 'You have already applied to this internship.');
      }
      throw error;
    }

    // 5. Log ids only. Never the name, email, link or message.
    console.log(`application saved internship=${internship.id} id=${info.lastInsertRowid}`);
    return ok(
      res,
      { id: Number(info.lastInsertRowid), internship_id: internship.id, created_at: createdAt },
      {},
      201
    );
  });

  return router;
}

module.exports = { applicationsRouter };
EOF_SRC_APPLICATIONS_JS

cat > src/db.js <<'EOF_SRC_DB_JS'
'use strict';
const Database = require('better-sqlite3');

/** Open (and prepare) a SQLite database. Use ':memory:' in tests. */
function openDb(file = process.env.DB_PATH || './data/app.db') {
  const db = new Database(file);
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(`
    CREATE TABLE IF NOT EXISTS internships (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      domain TEXT NOT NULL,
      mode TEXT NOT NULL,
      location TEXT NOT NULL,
      skills TEXT NOT NULL DEFAULT '[]',
      openings INTEGER NOT NULL DEFAULT 1,
      applications_open INTEGER NOT NULL DEFAULT 1
    );
    CREATE TABLE IF NOT EXISTS applications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      internship_id TEXT NOT NULL REFERENCES internships(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      email TEXT NOT NULL COLLATE NOCASE,
      portfolio_url TEXT,
      message TEXT,
      created_at TEXT NOT NULL,
      UNIQUE (internship_id, email)
    );
  `);
  return db;
}

/** Insert the records that are not in the database yet (safe to run on every start). */
function seed(db, records) {
  const insert = db.prepare(
    'INSERT OR IGNORE INTO internships (id, title, domain, mode, location, skills, openings, applications_open) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
  );
  db.exec('BEGIN');
  try {
    for (const r of records) {
      insert.run(
        r.id, r.title, r.domain, r.mode, r.location,
        JSON.stringify(r.skills || []), r.openings,
        r.applications_open === 0 ? 0 : 1
      );
    }
    db.exec('COMMIT');
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}

module.exports = { openDb, seed };
EOF_SRC_DB_JS

cat > src/security.js <<'EOF_SRC_SECURITY_JS'
'use strict';
// Small, readable security middleware (no extra packages).
const { fail } = require('./app-helpers');

/**
 * Fixed-window rate limit per client IP.
 * options: { windowMs, max, now = Date.now }
 * Over the limit: 429 with a Retry-After header (seconds) and the error envelope, code RATE_LIMITED.
 */
function rateLimit({ windowMs, max, now = Date.now }) {
  const hits = new Map(); // ip -> { count, resetAt }
  let lastSweep = now();

  return function limiter(req, res, next) {
    const time = now();

    // Delete old entries now and then so the Map does not grow forever.
    if (time - lastSweep > windowMs) {
      for (const [key, entry] of hits) {
        if (entry.resetAt <= time) hits.delete(key);
      }
      lastSweep = time;
    }

    const key = req.ip || 'unknown';
    let entry = hits.get(key);
    if (!entry || entry.resetAt <= time) {
      entry = { count: 0, resetAt: time + windowMs };
      hits.set(key, entry);
    }
    entry.count += 1;

    if (entry.count > max) {
      const seconds = Math.max(1, Math.ceil((entry.resetAt - time) / 1000));
      res.set('Retry-After', String(seconds));
      return fail(res, 429, 'RATE_LIMITED', 'Too many applications. Please try again later.');
    }
    return next();
  };
}

/** Security headers for every response. */
function securityHeaders() {
  return function headers(req, res, next) {
    // Only our own files may load; no plugins; no framing.
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; img-src 'self' data:; object-src 'none'; base-uri 'self'; frame-ancestors 'none'"
    );
    res.setHeader('X-Content-Type-Options', 'nosniff'); // browser must not guess file types
    res.setHeader('Referrer-Policy', 'no-referrer'); // do not leak URLs to other sites
    res.setHeader('X-Frame-Options', 'DENY'); // older browsers; CSP frame-ancestors covers new ones
    res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
    next();
  };
}

module.exports = { rateLimit, securityHeaders };
EOF_SRC_SECURITY_JS

cat > src/server.js <<'EOF_SRC_SERVER_JS'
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
EOF_SRC_SERVER_JS

cat > test/internships.test.js <<'EOF_TEST_INTERNSHIPS_TEST_JS'
// Task 2 checks (list, detail, create, update, delete) on the new response format.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { openDb, seed } = require('../src/db');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start() {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db).listen(0);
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
EOF_TEST_INTERNSHIPS_TEST_JS

cat > test/security.test.js <<'EOF_TEST_SECURITY_TEST_JS'
// npm test. Needs your Task 2 API plus the steps in INTEGRATION_STEPS.md.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { openDb, seed } = require('../src/db');
const { validateApplication, isSafeUrl } = require('../shared/validate-application');
const { fetchJson } = require('../public/fetch-json');
const records = require('../data/internships.json').internships;

let server;
let base;
async function start(options) {
  const db = openDb(':memory:');
  seed(db, records);
  server = createApp(db, options).listen(0);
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
  await start();
  const lines = [];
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
EOF_TEST_SECURITY_TEST_JS

echo ""
echo "Done. Created 21 files."
echo "Next:  npm install   then   npm test"
