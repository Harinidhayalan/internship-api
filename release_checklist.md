# Release checklist

## Code

- [x] All tests pass (Tasks 2, 3 and 4): 20 passing, 0 failing on 2026-12-15.
- [x] No console.log left in src/; the logger is used everywhere.
- [x] No secrets in the repository: .env is in .gitignore and .env.example holds names only.

## Product

- [x] Full journey works on a phone (details, apply, success message, tried on a real phone on the live site).
- [x] Every state has a next step: loading, empty (Show all internships), error (Retry), success (message).
- [x] Text is plain and consistent ("internship" everywhere).

## Operations

- [x] /api/health and /api/ready answer 200 on the live URL.
- [x] Health check path set on the host (/api/ready in Render > Settings).
- [x] Smoke test passes after deploy.
- [x] Rollback is known: on Render, open the service, Events, and roll back to the previous deploy.

## Quality

- [x] Lighthouse accessibility 95+ (board page; the dialogs are part of it).
- [ ] axe DevTools: not run (desktop only). Lighthouse accessibility audits and a keyboard walkthrough were used instead.
- [x] Performance budget met (see quality_audit.md).

## Docs

- [x] README: what, live URL, setup, env vars, seed, test, deploy, decisions, limits.
- [ ] Two-minute walkthrough video: not included in this submission yet (see walkthrough_script.md for the plan).
