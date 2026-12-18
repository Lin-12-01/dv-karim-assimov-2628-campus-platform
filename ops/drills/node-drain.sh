#!/usr/bin/env bash
# Node failure drill (cluster variant k3s-2-nodes): cordon + drain the k3s SERVER node while a
# probe hits the app through the ingress. App pods are rescheduled to the agent; the app keeps
# answering. Then uncordon. Output is also saved to docs/evidence/drill-node-drain.txt.
set -euo pipefail
usage() { echo "usage: $0   (no arguments; needs kubectl + gcloud)" >&2; exit 2; }
[[ $# -eq 0 ]] || usage
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec > >(tee "$ROOT/docs/evidence/drill-node-drain.txt") 2>&1
NODE=dv-karim-assimov-2628-k3s-server
echo "== $(date -u +%FT%TZ) before"
kubectl get nodes -o wide
kubectl -n helpdesk get pods -o wide
"$ROOT/ops/drills/probe.sh" 150 > /tmp/probe-drain.txt 2>&1 &
PROBE=$!
sleep 10
echo "== cordon + drain $NODE"
kubectl cordon "$NODE"
kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --timeout=180s
echo "== $(date -u +%FT%TZ) during (server drained)"
kubectl get nodes
kubectl -n helpdesk get pods -o wide
sleep 60
echo "== uncordon"
kubectl uncordon "$NODE"
wait $PROBE && RC=0 || RC=$?
cat /tmp/probe-drain.txt
echo "== $(date -u +%FT%TZ) after"
kubectl get nodes
kubectl -n helpdesk get pods -o wide
[[ $RC -eq 0 ]] && echo "RESULT: app kept answering during the node drain (0 failed requests)" || echo "RESULT: some requests failed"
exit $RC
