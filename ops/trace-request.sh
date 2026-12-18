#!/usr/bin/env bash
# Follow ONE request through the logs: send a request with a known X-Request-Id,
# then query Cloud Logging for that request_id (shipped by Fluent Bit).
#   ./ops/trace-request.sh [request-id]
set -euo pipefail
usage() { echo "usage: $0 [request-id]   (default: trace-<timestamp>)" >&2; exit 2; }
[[ "${1:-}" == "-h" ]] && usage
RID="${1:-trace-$(date +%s)}"
PROJECT=dv-karim-assimov-2628
IP="$(gcloud compute addresses describe $PROJECT-ingress-ip --region europe-west1 --project $PROJECT --format='value(address)')"
URL="http://tickets.$IP.sslip.io"
echo ">> POST /api/tickets with X-Request-Id: $RID"
curl -fsS -X POST "$URL/api/tickets" -H "x-request-id: $RID" -H 'content-type: application/json' \
  -d "{\"title\":\"Trace demo $RID\",\"priority\":\"low\"}"
echo
FILTER="resource.type=\"k8s_container\" AND resource.labels.namespace_name=\"helpdesk\" AND jsonPayload.request_id=\"$RID\""
echo ">> Cloud Logging filter:"
echo "   $FILTER"
for i in $(seq 1 12); do
  OUT="$(gcloud logging read "$FILTER" --project $PROJECT --freshness=10m --limit 10 \
    --format='table(timestamp, resource.labels.pod_name, jsonPayload.method, jsonPayload.path, jsonPayload.status, jsonPayload.duration_ms)')"
  if [[ -n "$OUT" ]]; then echo "$OUT"; exit 0; fi
  echo "   not ingested yet ($i/12)..."; sleep 10
done
echo "ERROR: no log entry with request_id=$RID after 2 minutes" >&2
exit 1
