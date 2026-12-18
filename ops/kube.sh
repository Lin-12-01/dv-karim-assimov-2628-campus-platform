#!/usr/bin/env bash
# kubectl access WITHOUT opening 6443 to the internet:
# 1) fetch the kubeconfig the k3s server published to Secret Manager,
# 2) open an IAP tunnel localhost:6443 -> server:6443 in the background.
# Then: export KUBECONFIG=~/.kube/dv-karim-assimov-2628.yaml && kubectl get nodes
set -euo pipefail

usage() { echo "usage: $0 [start|stop]   (default: start)" >&2; exit 2; }
ACTION="${1:-start}"
PROJECT="dv-karim-assimov-2628"
ZONE="europe-west1-b"
VM="dv-karim-assimov-2628-k3s-server"
KCFG="$HOME/.kube/dv-karim-assimov-2628.yaml"
PIDFILE="/tmp/dv-k3s-tunnel.pid"

case "$ACTION" in
  start)
    mkdir -p "$HOME/.kube"
    gcloud secrets versions access latest --secret "$PROJECT-kubeconfig" --project "$PROJECT" > "$KCFG"
    chmod 600 "$KCFG"
    if [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
      echo "tunnel already running (pid $(cat "$PIDFILE"))"
    else
      gcloud compute start-iap-tunnel "$VM" 6443 --local-host-port=localhost:6443 \
        --zone "$ZONE" --project "$PROJECT" > /tmp/dv-k3s-tunnel.log 2>&1 &
      echo $! > "$PIDFILE"
      for _ in $(seq 1 20); do
        if grep -q "Listening on port" /tmp/dv-k3s-tunnel.log 2>/dev/null; then break; fi
        sleep 1
      done
      echo "tunnel started (pid $(cat "$PIDFILE"))"
    fi
    echo "run:  export KUBECONFIG=$KCFG"
    ;;
  stop)
    if [[ -f "$PIDFILE" ]]; then kill "$(cat "$PIDFILE")" 2>/dev/null || true; rm -f "$PIDFILE"; fi
    echo "tunnel stopped"
    ;;
  *) usage ;;
esac
