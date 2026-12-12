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
