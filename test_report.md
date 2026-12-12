# Test report: secure integration

## Automated tests

Run with `npm test` (Node 24, Codespaces):

```
tests 15
pass 15
fail 0
```

Covers: list, filters and paging; detail and 404; create, update, delete; invalid data (400); shared form rules; security headers on every response; a good application (201); bad applications (400 with field details); duplicates in any letter case and closed internships (409); rate limit (429 with Retry-After); SQL injection through search; logs without applicant details; fetchJson retries (5xx and network errors, not 4xx).

## Manual checks in the browser

Checked at 360px wide with an automated browser (Playwright), and the list page on a phone.

| Case | Steps | Expected | Result |
|---|---|---|---|
| Phone view | Open the page on a phone | Cards, "Showing 10 of 24", Load more, closed role button disabled | Pass |
| Slow network | Not run (no throttling tool on the phone) | "Loading internships..." is shown while the request runs | Not tested |
| API down | Stop the server, reload | Error message with Retry; Retry works after restart | Pass |
| Empty result | Search "zzz" | Empty state with a way back | Pass |
| Client validation | Submit an empty form | Errors next to fields, focus on the first | Pass |
| Server validation | Skip the client check and send bad data | 400 details shown next to fields | Pass |
| Duplicate | Apply twice with the same email | 409 message, no second row | Pass |
| Closed role | Try a closed internship | Apply button disabled; API answers 409 | Pass |
| Rate limit | Send more applications than the limit | 429 message | Pass (automated test, limit set to 3) |
| Keyboard | Close the form with Escape | Focus returns to the Apply button | Pass |

## Problems found and fixed

- The Task 2 response format used "success" and plain error messages. Changed to "ok" and an error object with code, message and details. The earlier version is kept in `task2-api/`.
- Only 5 records were supplied; 19 more were added so the list, paging and closed-role cases can be tested.
