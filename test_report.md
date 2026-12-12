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
