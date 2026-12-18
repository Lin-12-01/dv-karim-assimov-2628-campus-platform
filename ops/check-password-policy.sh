#!/usr/bin/env bash
# Password-policy gate: calls /api/admin/check-password with weak and strong
# examples for this variant (min length 14, symbol NOT required) and fails if
# a weak password is accepted or a strong one is rejected.
set -euo pipefail

usage() {
  echo "usage: $0 <base-url>        e.g. $0 http://127.0.0.1:8000" >&2
  echo "reads PASSWORD_MIN_LENGTH / PASSWORD_REQUIRE_SYMBOL from variant.env" >&2
  exit 2
}
[[ $# -eq 1 ]] || usage
BASE="${1%/}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/variant.env"
MIN="$PASSWORD_MIN_LENGTH"
SYM="$PASSWORD_REQUIRE_SYMBOL"

WEAK=(
  "Short1Aa"            # too short
  "Helpdesk2026"        # 12 chars < 14
  "alllowercaseticket1" # no upper case
  "ALLUPPERCASETICKET1" # no lower case
  "NoDigitsInThisOne"   # no digit
  "password123"         # common
)
STRONG=(
  "HelpdeskTicket2026"
  "PrinterQueue42Fixed"
)

check() { # check <password> -> prints "ok min_length require_symbol"
  curl -fsS -X POST "$BASE/api/admin/check-password" \
    -H 'content-type: application/json' \
    -d "{\"password\": \"$1\"}" |
    python3 -c 'import json,sys; r=json.load(sys.stdin); print(r["ok"], r["min_length"], r.get("require_symbol"))'
}

fail=0
read -r _ got_min got_sym < <(check "${STRONG[0]}")
if [[ "$got_min" != "$MIN" ]]; then
  echo "FAIL: app min_length=$got_min, variant=$MIN"; fail=1
fi
if [[ "$SYM" == "no" && "$got_sym" != "False" ]] || [[ "$SYM" == "yes" && "$got_sym" != "True" ]]; then
  echo "FAIL: app require_symbol=$got_sym, variant=$SYM"; fail=1
fi

for pw in "${WEAK[@]}"; do
  read -r ok _ < <(check "$pw")
  if [[ "$ok" == "True" ]]; then echo "FAIL: weak password accepted: $pw"; fail=1; else echo "ok   weak rejected:   $pw"; fi
done
for pw in "${STRONG[@]}"; do
  read -r ok _ < <(check "$pw")
  if [[ "$ok" != "True" ]]; then echo "FAIL: strong password rejected: $pw"; fail=1; else echo "ok   strong accepted: $pw"; fi
done

if [[ $fail -ne 0 ]]; then
  echo "password policy gate: FAILED (variant min=$MIN symbol=$SYM)"
  exit 1
fi
echo "password policy gate: PASSED (variant min=$MIN symbol=$SYM)"
