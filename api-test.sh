#!/usr/bin/env bash
#
# curl test suite for the leaderboard API.
#
#   ./scripts/api_test.sh                      # against http://localhost:4000
#   BASE_URL=http://host:4000 ./scripts/api_test.sh
#   KEEP=1 ./scripts/api_test.sh               # don't delete the board at the end
#
# Requires: curl, jq. Exits non-zero if any check fails.
 
set -uo pipefail
 
BASE_URL="${BASE_URL:-http://localhost:4000}"
BOARD="${BOARD:-curl-test-$(date +%s)}"
API="$BASE_URL/api/leaderboards/$BOARD"
 
for cmd in curl jq; do
  command -v "$cmd" >/dev/null || { echo "error: '$cmd' is required" >&2; exit 2; }
done
 
if [ -t 1 ]; then
  GREEN=$'\e[32m'; RED=$'\e[31m'; BLUE=$'\e[34m'; BOLD=$'\e[1m'; RESET=$'\e[0m'
else
  GREEN=""; RED=""; BLUE=""; BOLD=""; RESET=""
fi
 
PASSED=0
FAILED=0
STATUS=""
BODY=""
 
# request METHOD PATH [JSON_BODY] -> sets STATUS and BODY
request() {
  local method=$1 url=$2 data=${3:-}
  local tmp; tmp=$(mktemp)
  echo "${BLUE}→ $method $url${data:+  $data}${RESET}"
 
  if [ -n "$data" ]; then
    STATUS=$(curl -sS -o "$tmp" -w '%{http_code}' -X "$method" "$url" \
      -H 'content-type: application/json' -H 'accept: application/json' -d "$data")
  else
    STATUS=$(curl -sS -o "$tmp" -w '%{http_code}' -X "$method" "$url" \
      -H 'accept: application/json')
  fi
  local rc=$?
  BODY=$(cat "$tmp"); rm -f "$tmp"
 
  if [ $rc -ne 0 ]; then
    echo "${RED}curl failed (exit $rc). Is the server running at $BASE_URL?${RESET}" >&2
    exit 2
  fi
 
  echo "  HTTP $STATUS"
  if [ -n "$BODY" ]; then jq . <<<"$BODY" 2>/dev/null | sed 's/^/  /' || echo "  $BODY"; fi
}
 
pass() { PASSED=$((PASSED + 1)); echo "  ${GREEN}✓ $1${RESET}"; }
fail() { FAILED=$((FAILED + 1)); echo "  ${RED}✗ $1${RESET}"; }
 
assert_status() {
  if [ "$STATUS" = "$1" ]; then pass "status $1"; else fail "expected status $1, got $STATUS"; fi
}
 
# assert_json JQ_EXPR EXPECTED_JSON  (compact, keys sorted alphabetically)
assert_json() {
  local actual
  actual=$(jq -cS "$1" <<<"$BODY" 2>/dev/null)
  if [ "$actual" = "$2" ]; then pass "$1 == $2"; else fail "$1: expected $2, got ${actual:-<invalid json>}"; fi
}
 
step() { echo; echo "${BOLD}== $1${RESET}"; }
 
echo "${BOLD}Leaderboard API tests${RESET} — board '$BOARD' at $BASE_URL"
 
# ---------------------------------------------------------------------------
step "1. New leaderboard starts empty"
# Boards are created implicitly by the first score; an unused one is empty.
request GET "$API"
assert_status 200
assert_json '.data.board' "\"$BOARD\""
assert_json '.data.total_players' '0'
assert_json '.data.entries' '[]'
 
# ---------------------------------------------------------------------------
step "2. Add scores"
request POST "$API/scores" '{"player":"alice","points":120}'
assert_status 200
assert_json '.data | {player, score}' '{"player":"alice","score":120}'
 
request POST "$API/scores" '{"player":"bob","points":90}'
assert_status 200
assert_json '.data.score' '90'
 
request POST "$API/scores" '{"player":"carol","points":75}'
assert_status 200
assert_json '.data.score' '75'
 
request POST "$API/scores" '{"player":"dave","points":200}'
assert_status 200
assert_json '.data | {score, rank}' '{"rank":1,"score":200}'
 
# Adding again increments rather than replaces: bob 90 + 10 = 100
request POST "$API/scores" '{"player":"bob","points":10}'
assert_status 200
assert_json '.data.score' '100'
 
# ---------------------------------------------------------------------------
step "3. Show the leaderboard"
request GET "$API"
assert_status 200
assert_json '.data.total_players' '4'
assert_json '[.data.entries[].player]' '["dave","alice","bob","carol"]'
assert_json '[.data.entries[].score]' '[200,120,100,75]'
assert_json '[.data.entries[].rank]' '[1,2,3,4]'
 
# ---------------------------------------------------------------------------
step "4. Update a score (carol: 75 → 300)"
request PUT "$API/players/carol" '{"score":300}'
assert_status 200   # 200 = existing player updated (201 would mean created)
assert_json '.data' '{"player":"carol","rank":1,"score":300}'
 
# ---------------------------------------------------------------------------
step "5. Show the leaderboard again"
request GET "$API"
assert_status 200
assert_json '.data.total_players' '4'
assert_json '[.data.entries[].player]' '["carol","dave","alice","bob"]'
assert_json '[.data.entries[].score]' '[300,200,120,100]'
 
request GET "$API/players/carol"
assert_status 200
assert_json '.data | {score, rank}' '{"rank":1,"score":300}'
 
# ---------------------------------------------------------------------------
if [ "${KEEP:-0}" = "1" ]; then
  echo; echo "KEEP=1: leaving board '$BOARD' in place"
else
  step "6. Clean up"
  request DELETE "$API"
  assert_status 204
fi
 
# ---------------------------------------------------------------------------
echo
TOTAL=$((PASSED + FAILED))
if [ "$FAILED" -eq 0 ]; then
  echo "${GREEN}${BOLD}All $TOTAL checks passed${RESET}"
else
  echo "${RED}${BOLD}$FAILED of $TOTAL checks failed${RESET}"
  exit 1
fi
