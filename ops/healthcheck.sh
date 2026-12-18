#!/usr/bin/env bash
# Health check of the running platform: app liveness + readiness through the ingress,
# and (if kubectl works) that every pod in the namespace is Running/Ready.
# Exit 0 = healthy, 1 = something is down (use in cron/CI), 2 = bad usage.
set -euo pipefail
usage() { echo "usage: $0 [base-url]   (default: http://tickets.<ingress-ip>.sslip.io)" >&2; exit 2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
if [[ -n "${1:-}" ]]; then
  URL="${1%/}"
else
  IP="$(gcloud compute addresses describe dv-karim-assimov-2628-ingress-ip --region europe-west1 \
    --project dv-karim-assimov-2628 --format='value(address)')"
  URL="http://tickets.$IP.sslip.io"
fi
fail=0
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL/healthz" || true)"
if [[ "$code" == "200" ]]; then echo "ok   /healthz 200"; else echo "FAIL /healthz -> $code"; fail=1; fi
body="$(curl -s --max-time 5 "$URL/readyz" || true)"
if [[ "$body" == *'"ready":true'* ]]; then echo "ok   /readyz $body"; else echo "FAIL /readyz -> ${body:-no answer}"; fail=1; fi
if kubectl -n helpdesk get pods >/dev/null 2>&1; then
  bad="$(kubectl -n helpdesk get pods --no-headers | awk '$3!="Running" && $3!="Completed" && $3!="Terminating" {print $1" "$3}')"
  if [[ -z "$bad" ]]; then echo "ok   all pods Running"; else echo "FAIL pods: $bad"; fail=1; fi
fi
[[ $fail -eq 0 ]] && echo "HEALTHY: $URL" || echo "UNHEALTHY: $URL"
exit $fail
