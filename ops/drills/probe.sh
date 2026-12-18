#!/usr/bin/env bash
# Sends a request to the app every 0.2 s for <seconds> and reports how many failed.
#   ./ops/drills/probe.sh <seconds> [path]      e.g. ./ops/drills/probe.sh 120 /api/tickets
set -euo pipefail
usage() { echo "usage: $0 <seconds> [path]" >&2; exit 2; }
[[ $# -ge 1 ]] || usage
DUR="$1"; PATH_="${2:-/api/tickets}"
IP="$(gcloud compute addresses describe dv-karim-assimov-2628-ingress-ip --region europe-west1 \
  --project dv-karim-assimov-2628 --format='value(address)')"
URL="http://tickets.$IP.sslip.io$PATH_"
end=$((SECONDS + DUR)); total=0; failed=0
while (( SECONDS < end )); do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "$URL" || true)"
  total=$((total + 1))
  if [[ "$code" != "200" ]]; then failed=$((failed + 1)); echo "$(date -u +%T) FAIL $code"; fi
  sleep 0.2
done
echo "probe: $URL  requests=$total failed=$failed"
[[ $failed -eq 0 ]]
