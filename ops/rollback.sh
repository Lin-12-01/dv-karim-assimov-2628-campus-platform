#!/usr/bin/env bash
# Roll back the app.
#   ./ops/rollback.sh            -> kubectl rollout undo (previous ReplicaSet revision)
#   ./ops/rollback.sh <tag>      -> redeploy a known image tag (git SHA or vX.Y.Z)
set -euo pipefail
usage() { echo "usage: $0 [image-tag]" >&2; exit 2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
NS=helpdesk
echo "before:"; kubectl -n "$NS" rollout history deploy/helpdesk | tail -5
if [[ -n "${1:-}" ]]; then
  "$(dirname "$0")/deploy.sh" "$1" "$1"
else
  kubectl -n "$NS" rollout undo deploy/helpdesk
  kubectl -n "$NS" rollout status deploy/helpdesk --timeout=300s
fi
echo "after:"; kubectl -n "$NS" rollout history deploy/helpdesk | tail -5
kubectl -n "$NS" get deploy helpdesk -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
