#!/usr/bin/env bash
# HPA drill (variant hpa_cpu_target = 70 %): run `hey` INSIDE the cluster against the app Service
# for a few minutes and watch the HorizontalPodAutoscaler scale out, then back in.
# Output -> docs/evidence/drill-hpa.txt
set -euo pipefail
usage() { echo "usage: $0 [minutes] [concurrency]   (default 4 40)" >&2; exit 2; }
[[ "${1:-}" == "-h" ]] && usage
MIN="${1:-4}"; C="${2:-40}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec > >(tee "$ROOT/docs/evidence/drill-hpa.txt") 2>&1
echo "== $(date -u +%FT%TZ) before"; kubectl -n helpdesk get hpa helpdesk
kubectl -n default delete pod load --ignore-not-found >/dev/null
kubectl -n default run load --image=williamyeh/hey --restart=Never -- \
  -z "${MIN}m" -c "$C" http://helpdesk.helpdesk.svc.cluster.local/api/tickets
END=$((SECONDS + MIN * 60 + 30))
while (( SECONDS < END )); do
  echo "$(date -u +%T) $(kubectl -n helpdesk get hpa helpdesk -o jsonpath='cpu={.status.currentMetrics[0].resource.current.averageUtilization}% replicas={.status.currentReplicas} desired={.status.desiredReplicas}')"
  sleep 15
done
echo "== hey summary"; kubectl -n default logs load | sed -n '1,25p'
kubectl -n default delete pod load --ignore-not-found >/dev/null
echo "== scale-in (stabilization 120 s, then 1 pod/min)"
for _ in $(seq 1 16); do
  echo "$(date -u +%T) $(kubectl -n helpdesk get hpa helpdesk -o jsonpath='cpu={.status.currentMetrics[0].resource.current.averageUtilization}% replicas={.status.currentReplicas} desired={.status.desiredReplicas}')"
  sleep 15
done
kubectl -n helpdesk get hpa helpdesk
