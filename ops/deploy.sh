#!/usr/bin/env bash
# Deploy an image tag to the k3s cluster (used by CD and by hand).
#   ./ops/deploy.sh <tag> [version]     e.g. ./ops/deploy.sh 3f2a9c1e... v0.1.0
# Needs kubectl pointed at the cluster (ops/kube.sh start, or CD's IAP tunnel).
# Waits for the rollout; if the new pods never become Ready -> automatic rollout undo, exit 1.
set -euo pipefail

usage() { echo "usage: $0 <image-tag> [app-version]" >&2; exit 2; }
[[ $# -ge 1 ]] || usage
TAG="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="dv-karim-assimov-2628"
REGION="europe-west1"
export IMAGE="$REGION-docker.pkg.dev/$PROJECT/$PROJECT-images/helpdesk:$TAG"
export APP_VERSION="${2:-$TAG}"
export GIT_SHA="${GIT_SHA:-$TAG}"
IP="$(gcloud compute addresses describe "$PROJECT-ingress-ip" --region "$REGION" --project "$PROJECT" --format='value(address)')"
export INGRESS_HOST="tickets.$IP.sslip.io"
export GRAFANA_HOST="grafana.$IP.sslip.io"
VARS='${IMAGE} ${INGRESS_HOST} ${GRAFANA_HOST} ${APP_VERSION} ${GIT_SHA}'
render() { envsubst "$VARS" < "$1"; }

echo ">> platform: External Secrets Operator + ClusterSecretStore"
kubectl apply -f "$ROOT/k8s/platform/10-external-secrets-operator.yaml"
for _ in $(seq 1 60); do
  kubectl get crd clustersecretstores.external-secrets.io >/dev/null 2>&1 && break
  sleep 5
done
kubectl wait --for=condition=established crd/clustersecretstores.external-secrets.io crd/externalsecrets.external-secrets.io --timeout=300s
kubectl -n external-secrets rollout status deploy/external-secrets-webhook --timeout=300s
kubectl apply -f "$ROOT/k8s/platform/20-cluster-secret-store.yaml"
kubectl apply -f "$ROOT/k8s/platform/30-traefik-config.yaml"

echo ">> monitoring: kube-prometheus-stack, Grafana secrets, ServiceMonitors, alerts, dashboard"
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
render "$ROOT/k8s/monitoring/10-kube-prometheus-stack.yaml" | kubectl apply -f -
kubectl apply -f "$ROOT/k8s/monitoring/20-secrets.yaml"
for _ in $(seq 1 90); do
  kubectl get crd servicemonitors.monitoring.coreos.com prometheusrules.monitoring.coreos.com >/dev/null 2>&1 && break
  sleep 5
done
kubectl apply -f "$ROOT/k8s/monitoring/30-servicemonitors.yaml" -f "$ROOT/k8s/monitoring/40-alerts.yaml"
kubectl -n monitoring create configmap helpdesk-dashboard --from-file="$ROOT/k8s/monitoring/dashboards/helpdesk.json" \
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -

echo ">> logging: Fluent Bit -> Cloud Logging"
kubectl apply -f "$ROOT/k8s/logging/10-fluent-bit.yaml"

echo ">> namespace + MySQL"
kubectl apply -f "$ROOT/k8s/app/00-namespace.yaml"
render "$ROOT/k8s/app/10-mysql.yaml" | kubectl apply -f -
kubectl -n helpdesk wait externalsecret/mysql-auth --for=condition=Ready --timeout=180s
kubectl -n helpdesk rollout status statefulset/mysql --timeout=600s

echo ">> app $IMAGE"
render "$ROOT/k8s/app/20-app.yaml" | kubectl apply -f -
kubectl -n helpdesk wait externalsecret/helpdesk-app --for=condition=Ready --timeout=180s
if ! kubectl -n helpdesk rollout status deploy/helpdesk --timeout=300s; then
  echo "!! rollout failed -> rolling back" >&2
  kubectl -n helpdesk rollout undo deploy/helpdesk
  kubectl -n helpdesk rollout status deploy/helpdesk --timeout=300s || true
  exit 1
fi
echo ">> backup CronJob (52 4 * * * UTC) + ops scripts"
kubectl -n helpdesk create configmap ops-scripts --from-file="$ROOT/ops/backup.sh" --dry-run=client -o yaml | kubectl apply -f -
render "$ROOT/k8s/app/30-backup.yaml" | kubectl apply -f -
echo "OK: http://$INGRESS_HOST  ($APP_VERSION)   Grafana: http://$GRAFANA_HOST"
