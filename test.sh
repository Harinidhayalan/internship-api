#!/usr/bin/env bash
# Usage: bash test.sh [base_url]   (default http://localhost:3000)
BASE="${1:-http://localhost:3000}"
PASS=0; FAIL=0
OUT=$(mktemp)

check() { # label expected method path [body]
  local label="$1" expected="$2" method="$3" path="$4" body="$5" code
  if [ -n "$body" ]; then
    code=$(curl -s -o "$OUT" -w "%{http_code}" -X "$method" -H "Content-Type: application/json" -d "$body" "$BASE$path")
  else
    code=$(curl -s -o "$OUT" -w "%{http_code}" -X "$method" "$BASE$path")
  fi
  if [ "$code" = "$expected" ]; then
    echo "PASS  $label (got $code)"; PASS=$((PASS+1))
  else
    echo "FAIL  $label (expected $expected, got $code)"; FAIL=$((FAIL+1))
    cat "$OUT"; echo
  fi
}

STAMP=$(date +%s)
EMAIL="student$STAMP@example.com"

echo "== Internship endpoints =="
check "List internships"            200 GET    /api/internships
check "Filter by mode"              200 GET    "/api/internships?mode=Remote"
check "Pagination"                  200 GET    "/api/internships?limit=2&page=2"
check "Get detail"                  200 GET    /api/internships/INT-102
check "Get missing internship"      404 GET    /api/internships/INT-999

check "Create internship"           201 POST   /api/internships '{"title":"Test Intern","domain":"Full Stack Development","mode":"Remote","location":"India","skills":["Node.js"],"openings":2}'
NEWID=$(sed -n 's/.*"id":"\(INT-[0-9]*\)".*/\1/p' "$OUT")
echo "      (created id: $NEWID)"
check "Create with missing title"   400 POST   /api/internships '{"domain":"UI/UX","mode":"Remote","location":"India","skills":[],"openings":1}'
check "Create with bad mode"        400 POST   /api/internships '{"title":"X","domain":"UI/UX","mode":"Anywhere","location":"India","skills":[],"openings":1}'
check "Update internship"           200 PUT    "/api/internships/$NEWID" '{"openings":5}'
check "Update missing internship"   404 PUT    /api/internships/INT-999 '{"openings":5}'
check "Update with invalid data"    400 PUT    "/api/internships/$NEWID" '{"openings":-1}'
check "Delete internship"           200 DELETE "/api/internships/$NEWID"
check "Delete again (not found)"    404 DELETE "/api/internships/$NEWID"

echo "== Application endpoints =="
check "Apply (valid)"               201 POST   /api/applications "{\"internship_id\":\"INT-101\",\"name\":\"Test Student\",\"email\":\"$EMAIL\",\"portfolio_url\":\"https://github.com/example\"}"
check "Apply again (duplicate)"     409 POST   /api/applications "{\"internship_id\":\"INT-101\",\"name\":\"Test Student\",\"email\":\"$EMAIL\"}"
check "Apply with missing name"     400 POST   /api/applications "{\"internship_id\":\"INT-101\",\"email\":\"a$EMAIL\"}"
check "Apply with invalid email"    400 POST   /api/applications '{"internship_id":"INT-101","name":"Test","email":"not-an-email"}'
check "Apply with unsafe URL"       400 POST   /api/applications "{\"internship_id\":\"INT-101\",\"name\":\"Test\",\"email\":\"b$EMAIL\",\"portfolio_url\":\"javascript:alert(1)\"}"
check "Apply to missing internship" 404 POST   /api/applications "{\"internship_id\":\"INT-999\",\"name\":\"Test\",\"email\":\"c$EMAIL\"}"

echo "== Bad JSON =="
check "Malformed JSON body"         400 POST   /api/applications '{bad json'

echo
echo "Result: $PASS passed, $FAIL failed"
rm -f "$OUT"
[ "$FAIL" -eq 0 ]
