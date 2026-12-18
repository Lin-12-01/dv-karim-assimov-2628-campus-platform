#!/usr/bin/env bash
# Rolling update with zero failed requests + rollback, under a probe:
# 1) roll the Deployment to the image of <old-tag> (default v0.1.0)  2) kubectl rollout undo back.
# Output -> docs/evidence/drill-rolling-update.txt
set -euo pipefail
usage() { echo "usage: $0 [old-tag]   (default v0.1.0)" >&2; exit 2; }
[[ "${1:-}" == "-h" ]] && usage
OLD="${1:-v0.1.0}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec > >(tee "$ROOT/docs/evidence/drill-rolling-update.txt") 2>&1
NS=helpdesk
REG=europe-west1-docker.pkg.dev/dv-karim-assimov-2628/dv-karim-assimov-2628-images/helpdesk
echo "== $(date -u +%FT%TZ) current: $(kubectl -n $NS get deploy helpdesk -o jsonpath='{.spec.template.spec.containers[0].image}')"
"$ROOT/ops/drills/probe.sh" 240 > /tmp/probe-rolling.txt 2>&1 &
PROBE=$!
sleep 5
echo "== rolling update to $OLD (maxSurge 1, maxUnavailable 0, readiness-gated)"
kubectl -n $NS patch deploy helpdesk --type=json -p "[
  {\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/image\",\"value\":\"$REG:$OLD\"},
  {\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/env/0/value\",\"value\":\"$OLD\"},
  {\"op\":\"replace\",\"path\":\"/metadata/annotations/kubernetes.io~1change-cause\",\"value\":\"drill: rolling update to $OLD\"}]"
kubectl -n $NS rollout status deploy/helpdesk --timeout=300s
kubectl -n $NS get pods -o wide
sleep 20
echo "== rollback: kubectl rollout undo"
kubectl -n $NS rollout undo deploy/helpdesk
kubectl -n $NS rollout status deploy/helpdesk --timeout=300s
kubectl -n $NS rollout history deploy/helpdesk | tail -6
echo "now: $(kubectl -n $NS get deploy helpdesk -o jsonpath='{.spec.template.spec.containers[0].image}')"
wait $PROBE && RC=0 || RC=$?
cat /tmp/probe-rolling.txt
[[ $RC -eq 0 ]] && echo "RESULT: rolling update + rollback with 0 failed requests" || echo "RESULT: some requests failed"
exit $RC
