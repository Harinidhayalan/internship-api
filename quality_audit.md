# Quality audit

Generated 2026-12-15 for https://internship-api-1q7h.onrender.com.
Lighthouse numbers: typed in by hand from pagespeed.web.dev. Mobile settings.

## Lighthouse (mobile)

| Page | Category | Before | After | Change | Main fix |
|---|---|---|---|---|---|
| Board (home) | Performance | 100 | 100 | +0 | Nothing to fix; already fast |
| Board (home) | Accessibility | 100 | 100 | +0 | Details dialog and focus handling added |
| Board (home) | Best practices | 100 | 100 | +0 | Favicon added (no 404 in the console) |
| Board (home) | SEO | 90 | 100 | +10 | Added a meta description |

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
| Largest Contentful Paint (mobile) | s | 2.5 | 1.1 | Yes |
| Total Blocking Time | ms | 200 | 0 | Yes |
| Cumulative Layout Shift |  | 0.1 | 0 | Yes |
| JavaScript sent (compressed) | KB | 60 | 4.4 | Yes |
| CSS sent (compressed) | KB | 20 | 1 | Yes |
| API list response time (p95, local) | ms | 150 | 2.2 | Yes |

## Regression (full journey, after the last change)

| Step | Expected result | Result | Notes |
|---|---|---|---|
| Open the board on a phone (360 px) | Cards, "Showing 10 of 24", no sideways scroll | Pass | Checked in an automated browser at 360 px on the finished build |
| Search by a skill; count updates | Status shows the new count | Pass | Checked in an automated browser at 360 px on the finished build |
| Filter by domain and mode together | Only matching cards | Pass | Checked in an automated browser at 360 px on the finished build |
| Open and close details with the keyboard | Enter opens, Escape closes, focus returns | Pass | Checked in an automated browser at 360 px on the finished build |
| Apply with valid details (201) | "Application sent" message | Pass | Checked in an automated browser at 360 px on the finished build |
| Apply again with the same email (409 message) | "already applied" message | Pass | Checked in an automated browser at 360 px on the finished build |
| Apply to a closed role | Button disabled; API answers 409 | Pass | Checked in an automated browser at 360 px on the finished build |
| Submit an empty form | Field errors, focus on the first field | Pass | Checked in an automated browser at 360 px on the finished build |
| Stop the API | Error state with Retry; Retry works after restart | Pass | Checked in an automated browser at 360 px on the finished build |
| Load more until the last page | Button hides, focus moves to a card | Pass | Checked in an automated browser at 360 px on the finished build |
| Health and ready answer 200 | Both 200 on the live URL | Pass | node scripts/audit.mjs, 2026-12-15 |
| Smoke test passes on the deployed URL | Exit code 0 | Pass | Output below |
| Logs show request ids and no personal data | JSON lines, no names or emails | Pass | Automated tests: 20 passing, 0 failing |

## Smoke test output (https://internship-api-1q7h.onrender.com)

```
PASS  GET /api/health is 200  (193 ms)
PASS  GET /api/ready is 200  (225 ms)
PASS  list returns the envelope  (89 ms)
PASS  unknown id is 404 with the error envelope  (84 ms)
PASS  security headers present  (84 ms)
PASS  home page loads in under 2 seconds  (84 ms)

All checks passed
```
